"""Student learning progress, weak-topic analytics, and dashboard aggregation service."""

from typing import Any, Dict, List

from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app.models.document import Document
from app.models.lesson import InterruptionRecord, Lesson
from app.models.progress import StudentProgress
from app.models.quiz import Quiz, QuizAttempt
from app.models.subject import Subject, Topic
from app.models.user import User


class ProgressService:
    """Computes real-time dashboard and weak-topic analytics solely from persisted DB records."""

    def __init__(self, db: Session) -> None:
        self.db = db

    def get_dashboard(self, user: User) -> Dict[str, Any]:
        total_subjects = self.db.scalar(select(func.count(Subject.id))) or 0

        lessons = list(
            self.db.scalars(
                select(Lesson)
                .options(
                    selectinload(Lesson.topic).selectinload(Topic.subject),
                    selectinload(Lesson.state),
                    selectinload(Lesson.interruptions),
                )
                .where(Lesson.user_id == user.id)
                .order_by(Lesson.updated_at.desc(), Lesson.id.desc())
            ).all()
        )
        lessons_started = len(lessons)
        lessons_completed = sum(1 for l in lessons if l.status == "COMPLETED")
        completion_rate = (
            round((lessons_completed / lessons_started) * 100.0, 1) if lessons_started > 0 else 0.0
        )

        attempts = list(
            self.db.scalars(
                select(QuizAttempt)
                .options(selectinload(QuizAttempt.quiz).selectinload(Quiz.topic))
                .where(QuizAttempt.user_id == user.id)
                .order_by(QuizAttempt.submitted_at.desc())
            ).all()
        )
        total_quiz_attempts = len(attempts)
        avg_accuracy = (
            round(sum(a.accuracy_pct for a in attempts) / total_quiz_attempts, 1)
            if total_quiz_attempts > 0
            else 0.0
        )

        total_interruptions = (
            self.db.scalar(
                select(func.count(InterruptionRecord.id))
                .join(Lesson, Lesson.id == InterruptionRecord.lesson_id)
                .where(Lesson.user_id == user.id)
            )
            or 0
        )

        uploaded_docs = (
            self.db.scalar(select(func.count(Document.id)).where(Document.user_id == user.id)) or 0
        )

        topic_items = self.get_topic_progress_list(user.id)
        weak_topics = [t for t in topic_items if t["is_weak_topic"]]

        recent_lessons = [
            {
                "id": l.id,
                "topic_id": l.topic_id,
                "topic_name": l.topic.name,
                "subject_name": l.topic.subject.name,
                "learning_level": l.learning_level,
                "status": l.status,
                "current_step_index": l.state.current_step_index if l.state else 0,
                "total_steps": l.state.total_steps if l.state else 0,
                "current_subtopic": l.state.current_subtopic if l.state else "",
                "interruption_count": len(l.interruptions),
                "updated_at": l.updated_at.isoformat(),
            }
            for l in lessons[:6]
        ]

        recent_quiz_attempts = [
            {
                "id": a.id,
                "quiz_id": a.quiz_id,
                "quiz_title": a.quiz.title,
                "topic_name": a.quiz.topic.name,
                "score": a.score,
                "max_score": a.max_score,
                "accuracy_pct": a.accuracy_pct,
                "submitted_at": a.submitted_at.isoformat(),
            }
            for a in attempts[:6]
        ]

        return {
            "student_name": user.full_name,
            "preferred_level": user.preferred_level,
            "total_subjects": total_subjects,
            "lessons_started": lessons_started,
            "lessons_completed": lessons_completed,
            "lesson_completion_rate": completion_rate,
            "total_quiz_attempts": total_quiz_attempts,
            "average_quiz_accuracy": avg_accuracy,
            "total_interruptions_handled": total_interruptions,
            "uploaded_documents_count": uploaded_docs,
            "recent_lessons": recent_lessons,
            "weak_topics": weak_topics,
            "topic_progress": topic_items,
            "recent_quiz_attempts": recent_quiz_attempts,
        }

    def get_topic_progress_list(self, user_id: int) -> List[Dict[str, Any]]:
        rows = list(
            self.db.scalars(
                select(StudentProgress)
                .options(selectinload(StudentProgress.topic).selectinload(Topic.subject))
                .where(StudentProgress.user_id == user_id)
                .order_by(StudentProgress.last_activity_at.desc())
            ).all()
        )
        items: List[Dict[str, Any]] = []
        for p in rows:
            is_weak = p.is_weak_topic or (p.quiz_attempts_count > 0 and p.latest_quiz_accuracy < 70.0)
            recommendation = self._build_recommendation(p, is_weak)
            items.append(
                {
                    "topic_id": p.topic_id,
                    "topic_name": p.topic.name,
                    "subject_name": p.topic.subject.name,
                    "lessons_started": p.lessons_started,
                    "lessons_completed": p.lessons_completed,
                    "best_quiz_accuracy": round(p.best_quiz_accuracy, 1),
                    "latest_quiz_accuracy": round(p.latest_quiz_accuracy, 1),
                    "quiz_attempts_count": p.quiz_attempts_count,
                    "interruption_count": p.interruption_count,
                    "is_weak_topic": is_weak,
                    "mastery_status": p.mastery_status,
                    "recommendation": recommendation,
                }
            )
        return items

    @staticmethod
    def _build_recommendation(p: StudentProgress, is_weak: bool) -> str:
        if is_weak:
            return f"Review '{p.topic.name}' with simpler examples and retake the topic quiz (target >= 75%)."
        if p.lessons_completed == 0 and p.lessons_started > 0:
            return f"Continue your paused or in-progress '{p.topic.name}' lesson."
        if p.quiz_attempts_count == 0 and p.lessons_completed > 0:
            return f"Lesson completed—take a quiz on '{p.topic.name}' to verify mastery."
        return f"Strong progress in '{p.topic.name}'. Try Advanced level or move to the next topic."
