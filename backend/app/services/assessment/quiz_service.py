"""Quiz generation, grading, and weak-topic detection service."""

from typing import Dict, List, Optional

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.exceptions import EntityNotFoundError, ForbiddenError
from app.database.base import utcnow
from app.models.progress import StudentProgress
from app.models.quiz import Quiz, QuizAttempt, QuizQuestion
from app.repositories.subject_repo import SubjectRepository
from app.services.ai.base_provider import BaseAIProvider
from app.services.ai.provider_factory import get_ai_provider
from app.services.rag.retrieval_service import RetrievalService


class QuizService:
    """Handles adaptive quiz generation, scoring, and mastery updates."""

    def __init__(self, db: Session, ai_provider: Optional[BaseAIProvider] = None) -> None:
        self.db = db
        self.subject_repo = SubjectRepository(db)
        self.ai = ai_provider or get_ai_provider()
        self.rag = RetrievalService(db)

    async def generate_quiz(
        self,
        user_id: int,
        topic_id: int,
        difficulty: str,
        num_questions: int,
        lesson_id: Optional[int] = None,
    ) -> Quiz:
        topic = self.subject_repo.get_topic(topic_id)
        if topic is None:
            raise EntityNotFoundError(f"Topic {topic_id} not found.")

        rag_res = await self.rag.search(user_id=user_id, query=topic.name, topic_id=topic_id, top_k=3)
        raw_questions = await self.ai.generate_quiz(
            subject_name=topic.subject.name,
            topic_name=topic.name,
            difficulty=difficulty,
            num_questions=num_questions,
            rag_notes=rag_res["results"] if rag_res["sufficient_context"] else [],
        )

        quiz = Quiz(
            topic_id=topic_id,
            lesson_id=lesson_id,
            user_id=user_id,
            title=f"{topic.name} — {difficulty} Quiz",
            difficulty=difficulty,
            total_questions=len(raw_questions),
        )
        self.db.add(quiz)
        self.db.flush()

        for idx, q in enumerate(raw_questions, start=1):
            self.db.add(
                QuizQuestion(
                    quiz_id=quiz.id,
                    question_index=idx,
                    question_type=q.get("question_type", "mcq"),
                    prompt=q["prompt"],
                    options_json=list(q.get("options_json", [])),
                    correct_answer=str(q["correct_answer"]),
                    hint=str(q.get("hint", "")),
                    explanation=str(q.get("explanation", "")),
                )
            )

        self.db.commit()
        return self.get_quiz(quiz.id, user_id)

    def get_quiz(self, quiz_id: int, user_id: int) -> Quiz:
        stmt = (
            select(Quiz)
            .options(selectinload(Quiz.questions), selectinload(Quiz.attempts))
            .where(Quiz.id == quiz_id)
        )
        quiz = self.db.scalar(stmt)
        if quiz is None:
            raise EntityNotFoundError(f"Quiz {quiz_id} not found.")
        if quiz.user_id != user_id:
            raise ForbiddenError("You do not have access to this quiz.")
        return quiz

    def list_quizzes_by_topic(self, user_id: int, topic_id: int) -> List[Quiz]:
        stmt = (
            select(Quiz)
            .options(selectinload(Quiz.questions))
            .where(Quiz.user_id == user_id, Quiz.topic_id == topic_id)
            .order_by(Quiz.created_at.desc(), Quiz.id.desc())
        )
        return list(self.db.scalars(stmt).all())

    async def submit_quiz(self, quiz_id: int, user_id: int, answers: Dict[int, str]) -> QuizAttempt:
        quiz = self.get_quiz(quiz_id, user_id)
        total_score = 0.0
        max_score = float(len(quiz.questions))
        feedback_items: List[dict] = []

        for q in quiz.questions:
            student_ans = str(answers.get(q.id, "")).strip()
            if q.question_type == "mcq":
                is_correct = student_ans.lower() == q.correct_answer.strip().lower()
                awarded = 1.0 if is_correct else 0.0
                eval_note = q.explanation
            else:
                eval_res = await self.ai.evaluate_short_answer(q.prompt, q.correct_answer, student_ans)
                is_correct = bool(eval_res.get("is_correct", False))
                awarded = float(eval_res.get("score_awarded", 0.0))
                eval_note = f"{eval_res.get('feedback', '')} {q.explanation}".strip()

            total_score += awarded
            feedback_items.append(
                {
                    "question_id": q.id,
                    "question_index": q.question_index,
                    "prompt": q.prompt,
                    "student_answer": student_ans,
                    "correct_answer": q.correct_answer,
                    "is_correct": is_correct,
                    "score_awarded": round(awarded, 2),
                    "explanation": eval_note,
                }
            )

        accuracy = round((total_score / max_score) * 100.0, 2) if max_score > 0 else 0.0
        attempt = QuizAttempt(
            quiz_id=quiz.id,
            user_id=user_id,
            answers_json={str(k): v for k, v in answers.items()},
            feedback_json=feedback_items,
            score=round(total_score, 2),
            max_score=max_score,
            accuracy_pct=accuracy,
        )
        self.db.add(attempt)
        self._update_topic_progress_from_quiz(user_id=user_id, topic_id=quiz.topic_id, accuracy=accuracy)
        self.db.commit()
        self.db.refresh(attempt)
        return attempt

    def get_quiz_results(self, quiz_id: int, user_id: int) -> List[QuizAttempt]:
        quiz = self.get_quiz(quiz_id, user_id)
        return list(quiz.attempts)

    def _update_topic_progress_from_quiz(self, user_id: int, topic_id: int, accuracy: float) -> None:
        prog = self.db.scalar(
            select(StudentProgress).where(
                StudentProgress.user_id == user_id,
                StudentProgress.topic_id == topic_id,
            )
        )
        if prog is None:
            prog = StudentProgress(user_id=user_id, topic_id=topic_id)
            self.db.add(prog)
            self.db.flush()

        prog.quiz_attempts_count += 1
        prog.latest_quiz_accuracy = accuracy
        prog.best_quiz_accuracy = max(prog.best_quiz_accuracy, accuracy)
        prog.last_activity_at = utcnow()

        if accuracy < 70.0:
            prog.is_weak_topic = True
            prog.mastery_status = "needs_revision"
        elif accuracy >= 85.0:
            prog.is_weak_topic = False
            prog.mastery_status = "mastered"
        else:
            prog.is_weak_topic = False
            prog.mastery_status = "proficient"
