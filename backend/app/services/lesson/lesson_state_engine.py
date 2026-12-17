"""Deterministic Interruption-Aware Lesson State Machine & Orchestration Engine."""

from typing import Any, Dict, List, Optional, Set

from sqlalchemy.orm import Session

from app.core.exceptions import (
    EntityNotFoundError,
    ForbiddenError,
    InvalidStateTransitionError,
)
from app.database.base import utcnow
from app.models.lesson import Lesson, LessonState
from app.models.progress import StudentProgress, WhiteboardSnapshot
from app.repositories.lesson_repo import LessonRepository
from app.repositories.subject_repo import SubjectRepository
from app.services.ai.base_provider import BaseAIProvider
from app.services.ai.provider_factory import get_ai_provider
from app.services.rag.retrieval_service import RetrievalService
from app.services.whiteboard.command_validator import validate_whiteboard_commands

FSM_STATES = {
    "IDLE",
    "TEACHING",
    "INTERRUPTED",
    "ANSWERING_QUESTION",
    "WAITING_TO_RESUME",
    "RESUMING",
    "COMPLETED",
}

VALID_TRANSITIONS: Dict[str, Set[str]] = {
    "IDLE": {"TEACHING"},
    "TEACHING": {"TEACHING", "INTERRUPTED", "COMPLETED"},
    "INTERRUPTED": {"ANSWERING_QUESTION"},
    "ANSWERING_QUESTION": {"WAITING_TO_RESUME"},
    "WAITING_TO_RESUME": {"ANSWERING_QUESTION", "RESUMING", "COMPLETED"},
    "RESUMING": {"TEACHING", "COMPLETED"},
    "COMPLETED": set(),
}

ALLOWED_ACTIONS_BY_STATE: Dict[str, List[str]] = {
    "IDLE": ["start"],
    "TEACHING": ["next", "interrupt", "simplify", "repeat", "complete"],
    "INTERRUPTED": ["answer"],
    "ANSWERING_QUESTION": ["deliver_answer"],
    "WAITING_TO_RESUME": ["followup", "resume", "complete"],
    "RESUMING": ["deliver_bridge"],
    "COMPLETED": ["take_quiz"],
}


class LessonStateEngine:
    """Core innovation: deterministic state machine preserving lesson continuity across interruptions."""

    def __init__(self, db: Session, ai_provider: Optional[BaseAIProvider] = None) -> None:
        self.db = db
        self.lesson_repo = LessonRepository(db)
        self.subject_repo = SubjectRepository(db)
        self.ai = ai_provider or get_ai_provider()
        self.rag = RetrievalService(db)

    @staticmethod
    def validate_transition(current_state: str, target_state: str) -> None:
        allowed = VALID_TRANSITIONS.get(current_state, set())
        if target_state not in allowed:
            raise InvalidStateTransitionError(
                message=(
                    f"Cannot transition lesson from '{current_state}' to '{target_state}'. "
                    f"Allowed actions in '{current_state}': {ALLOWED_ACTIONS_BY_STATE.get(current_state, [])}."
                ),
                details={
                    "current_state": current_state,
                    "requested_target": target_state,
                    "allowed_actions": ALLOWED_ACTIONS_BY_STATE.get(current_state, []),
                },
            )

    def _get_owned_lesson(self, lesson_id: int, user_id: int) -> Lesson:
        lesson = self.lesson_repo.get_lesson_detail(lesson_id)
        if lesson is None:
            raise EntityNotFoundError(f"Lesson {lesson_id} not found.")
        if lesson.user_id != user_id:
            raise ForbiddenError("You do not have access to this lesson.")
        if lesson.state is None:
            raise EntityNotFoundError(f"Lesson state missing for lesson {lesson_id}.")
        return lesson

    @staticmethod
    def _check_idempotency(state: LessonState, client_request_id: Optional[str]) -> Optional[Dict[str, Any]]:
        if (
            client_request_id
            and state.last_request_id == client_request_id
            and state.last_response_json is not None
        ):
            cached = dict(state.last_response_json)
            cached["idempotent_replay"] = True
            return cached
        return None

    async def create_lesson(self, user_id: int, topic_id: int, learning_level: str) -> Lesson:
        topic = self.subject_repo.get_topic(topic_id)
        if topic is None:
            raise EntityNotFoundError(f"Topic {topic_id} not found.")

        curriculum = await self.ai.generate_curriculum(
            subject_name=topic.subject.name,
            topic_name=topic.name,
            learning_level=learning_level,
            default_objectives=list(topic.default_objectives_json or []),
        )
        lesson = self.lesson_repo.create_lesson_with_state(
            user_id=user_id,
            topic_id=topic_id,
            learning_level=learning_level,
            title=f"{topic.name} ({learning_level})",
            curriculum=curriculum,
        )
        self._upsert_progress(user_id=user_id, topic_id=topic_id, started_delta=1)
        return lesson

    async def ask_diagnostic(
        self, lesson_id: int, user_id: int, client_request_id: Optional[str] = None
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        if state.fsm_state != "IDLE":
            raise InvalidStateTransitionError(
                f"Diagnostic warm-up is only available before starting the lesson (currently '{state.fsm_state}')."
            )

        raw_ai = await self.ai.generate_diagnostic_question(
            {
                "subject_name": lesson.topic.subject.name,
                "topic_name": lesson.topic.name,
                "learning_level": lesson.learning_level,
                "objectives": list(lesson.topic.default_objectives_json or []),
            }
        )
        step0 = state.curriculum_json[0]
        payload = self._normalize_payload(raw_ai, mode="diagnostic", step=step0, sources=[])

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="diagnostic",
            content=self._format_teacher_text(payload),
            step_index=0,
            structured_payload=payload,
        )
        self._save_ai_whiteboard(lesson.id, 0, payload["title"], payload["whiteboard_commands"])
        return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

    async def start_lesson(
        self,
        lesson_id: int,
        user_id: int,
        client_request_id: Optional[str] = None,
        prior_knowledge: Optional[str] = None,
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        self.validate_transition(state.fsm_state, "TEACHING")

        student_msg = None
        cleaned_prior = (prior_knowledge or "").strip()
        if cleaned_prior:
            student_msg = self.lesson_repo.add_message(
                lesson_id=lesson.id,
                sender="student",
                message_type="diagnostic_answer",
                content=cleaned_prior,
                step_index=0,
            )

        step = state.curriculum_json[0]
        rag_sources = await self._retrieve_rag(user_id, lesson.topic_id, f"{lesson.topic.name} {step['subtopic']}")
        ctx = self._build_step_context(lesson, state, step, rag_sources)
        if cleaned_prior:
            ctx["prior_knowledge"] = cleaned_prior
        raw_ai = await self.ai.generate_teaching_step(ctx)
        payload = self._normalize_payload(raw_ai, mode="teaching", step=step, sources=rag_sources)

        state.fsm_state = "TEACHING"
        state.current_step_index = 0
        state.current_subtopic = step["subtopic"]
        state.current_explanation = payload["explanation"]
        lesson.status = "TEACHING"

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="teaching",
            content=self._format_teacher_text(payload),
            step_index=0,
            structured_payload=payload,
            sources=rag_sources,
        )
        self._save_ai_whiteboard(lesson.id, 0, step["title"], payload["whiteboard_commands"])
        self.lesson_repo.create_snapshot(
            lesson_id=lesson.id,
            fsm_state="TEACHING",
            step_index=0,
            subtopic=step["subtopic"],
            reason="lesson_started",
            payload=self._snapshot_dict(state),
        )

        return self._finalize_turn(lesson, state, teacher_msg, student_msg, payload, client_request_id)

    async def next_step(
        self, lesson_id: int, user_id: int, client_request_id: Optional[str] = None
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        if state.fsm_state != "TEACHING":
            self.validate_transition(state.fsm_state, "TEACHING")

        completed = list(state.completed_steps_json or [])
        pending = list(state.pending_steps_json or [])
        curr_idx = state.current_step_index
        curr_step = state.curriculum_json[curr_idx]

        if curr_idx not in completed:
            completed.append(curr_idx)
        if curr_idx in pending:
            pending.remove(curr_idx)

        state.completed_steps_json = completed
        state.pending_steps_json = pending
        state.last_completed_concept = curr_step["subtopic"]

        next_idx = curr_idx + 1
        if next_idx >= state.total_steps:
            return await self._complete_lesson_internal(lesson, state, client_request_id)

        next_step = state.curriculum_json[next_idx]
        rag_sources = await self._retrieve_rag(
            user_id, lesson.topic_id, f"{lesson.topic.name} {next_step['subtopic']} {next_step['title']}"
        )
        state.current_step_index = next_idx
        state.current_subtopic = next_step["subtopic"]

        raw_ai = await self.ai.generate_teaching_step(
            self._build_step_context(lesson, state, next_step, rag_sources)
        )
        payload = self._normalize_payload(raw_ai, mode="teaching", step=next_step, sources=rag_sources)
        state.current_explanation = payload["explanation"]

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="teaching",
            content=self._format_teacher_text(payload),
            step_index=next_idx,
            structured_payload=payload,
            sources=rag_sources,
        )
        self._save_ai_whiteboard(lesson.id, next_idx, next_step["title"], payload["whiteboard_commands"])
        self.lesson_repo.create_snapshot(
            lesson_id=lesson.id,
            fsm_state="TEACHING",
            step_index=next_idx,
            subtopic=next_step["subtopic"],
            reason="step_advanced",
            payload=self._snapshot_dict(state),
        )

        return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

    async def interrupt_lesson(
        self,
        lesson_id: int,
        user_id: int,
        question: str,
        client_request_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        # Step 1: Validate transition TEACHING -> INTERRUPTED
        self.validate_transition(state.fsm_state, "INTERRUPTED")
        state.fsm_state = "INTERRUPTED"
        lesson.status = "INTERRUPTED"

        # Step 2: Save immutable checkpoint BEFORE answering
        paused_step_idx = state.current_step_index
        paused_subtopic = state.current_subtopic
        paused_step = state.curriculum_json[paused_step_idx]

        self.lesson_repo.create_snapshot(
            lesson_id=lesson.id,
            fsm_state="INTERRUPTED",
            step_index=paused_step_idx,
            subtopic=paused_subtopic,
            reason="interrupted_checkpoint",
            payload=self._snapshot_dict(state),
        )

        # Step 3: Transition INTERRUPTED -> ANSWERING_QUESTION
        self.validate_transition("INTERRUPTED", "ANSWERING_QUESTION")
        state.fsm_state = "ANSWERING_QUESTION"

        student_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="student",
            message_type="interruption",
            content=question.strip(),
            step_index=paused_step_idx,
        )

        rag_sources = await self._retrieve_rag(user_id, lesson.topic_id, question)
        interruption_history = [
            {"q": r.question_text, "a": r.answer_text} for r in lesson.interruptions
        ]
        recent_history = self._recent_history(lesson)
        raw_ai = await self.ai.answer_interruption(
            {
                "topic_name": lesson.topic.name,
                "subject_name": lesson.topic.subject.name,
                "learning_level": lesson.learning_level,
                "paused_subtopic": paused_subtopic,
                "paused_step_index": paused_step_idx,
                "question": question.strip(),
                "is_followup": False,
                "interruption_history": interruption_history,
                "recent_history": recent_history,
                "rag_sources": rag_sources,
            }
        )
        payload = self._normalize_payload(
            raw_ai,
            mode="interruption_answer",
            step=paused_step,
            sources=rag_sources,
        )

        # Step 4: Record interruption & transition ANSWERING_QUESTION -> WAITING_TO_RESUME
        self.lesson_repo.create_interruption(
            lesson_id=lesson.id,
            paused_subtopic=paused_subtopic,
            paused_step_index=paused_step_idx,
            question_text=question.strip(),
            answer_text=payload["explanation"],
        )
        self._upsert_progress(user_id=user_id, topic_id=lesson.topic_id, interruption_delta=1)

        self.validate_transition("ANSWERING_QUESTION", "WAITING_TO_RESUME")
        state.fsm_state = "WAITING_TO_RESUME"
        lesson.status = "WAITING_TO_RESUME"

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="interruption",
            content=self._format_teacher_text(payload),
            step_index=paused_step_idx,
            structured_payload=payload,
            sources=rag_sources,
        )
        self._save_ai_whiteboard(
            lesson.id, paused_step_idx, f"Q&A: {paused_subtopic}", payload["whiteboard_commands"]
        )

        return self._finalize_turn(lesson, state, teacher_msg, student_msg, payload, client_request_id)

    async def answer_followup(
        self,
        lesson_id: int,
        user_id: int,
        question: str,
        client_request_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        self.validate_transition(state.fsm_state, "ANSWERING_QUESTION")
        state.fsm_state = "ANSWERING_QUESTION"

        paused_step_idx = state.current_step_index
        paused_subtopic = state.current_subtopic
        paused_step = state.curriculum_json[paused_step_idx]

        student_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="student",
            message_type="followup",
            content=question.strip(),
            step_index=paused_step_idx,
        )

        rag_sources = await self._retrieve_rag(user_id, lesson.topic_id, question)
        interruption_history = [
            {"q": r.question_text, "a": r.answer_text} for r in lesson.interruptions
        ]
        recent_history = self._recent_history(lesson)
        raw_ai = await self.ai.answer_interruption(
            {
                "topic_name": lesson.topic.name,
                "subject_name": lesson.topic.subject.name,
                "learning_level": lesson.learning_level,
                "paused_subtopic": paused_subtopic,
                "paused_step_index": paused_step_idx,
                "question": question.strip(),
                "is_followup": True,
                "interruption_history": interruption_history,
                "recent_history": recent_history,
                "rag_sources": rag_sources,
            }
        )
        payload = self._normalize_payload(
            raw_ai,
            mode="followup_answer",
            step=paused_step,
            sources=rag_sources,
        )

        open_rec = self.lesson_repo.get_open_interruption(lesson.id)
        if open_rec is not None:
            open_rec.followup_count += 1
            open_rec.answer_text = f"{open_rec.answer_text}\n[Follow-up]: {payload['explanation']}"

        self.validate_transition("ANSWERING_QUESTION", "WAITING_TO_RESUME")
        state.fsm_state = "WAITING_TO_RESUME"
        lesson.status = "WAITING_TO_RESUME"

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="followup",
            content=self._format_teacher_text(payload),
            step_index=paused_step_idx,
            structured_payload=payload,
            sources=rag_sources,
        )
        # Note: paused_step_index, completed_steps_json, pending_steps_json remain UNTOUCHED!
        return self._finalize_turn(lesson, state, teacher_msg, student_msg, payload, client_request_id)

    async def resume_lesson(
        self,
        lesson_id: int,
        user_id: int,
        client_request_id: Optional[str] = None,
        stay_on_step: bool = False,
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        self.validate_transition(state.fsm_state, "RESUMING")
        state.fsm_state = "RESUMING"
        lesson.status = "RESUMING"

        open_rec = self.lesson_repo.get_open_interruption(lesson.id)
        if open_rec is not None:
            open_rec.status = "resolved"
            open_rec.resolved_at = utcnow()

        paused_idx = state.current_step_index
        paused_step = state.curriculum_json[paused_idx]

        if stay_on_step:
            rag_sources = await self._retrieve_rag(
                user_id, lesson.topic_id, f"{lesson.topic.name} {paused_step['subtopic']}"
            )
            ctx = self._build_step_context(lesson, state, paused_step, rag_sources)
            ctx["paused_subtopic"] = paused_step["subtopic"]
            ctx["step_check_answered"] = False
            raw_ai = await self.ai.generate_resume_bridge(ctx)
            payload = self._normalize_payload(
                raw_ai, mode="resume_bridge", step=paused_step, sources=rag_sources
            )
            payload["resume_reminder"] = (
                f"Welcome back! Let's return to the exact point where we paused: "
                f"Step {paused_idx + 1} ('{paused_step['subtopic']}') and check our understanding."
            )

            self.validate_transition("RESUMING", "TEACHING")
            state.fsm_state = "TEACHING"
            lesson.status = "TEACHING"

            teacher_msg = self.lesson_repo.add_message(
                lesson_id=lesson.id,
                sender="teacher",
                message_type="resume_bridge",
                content=self._format_teacher_text(payload),
                step_index=paused_idx,
                structured_payload=payload,
                sources=rag_sources,
            )
            self._save_ai_whiteboard(
                lesson.id, paused_idx, paused_step["title"], payload["whiteboard_commands"]
            )
            self.lesson_repo.create_snapshot(
                lesson_id=lesson.id,
                fsm_state="TEACHING",
                step_index=paused_idx,
                subtopic=paused_step["subtopic"],
                reason="lesson_resumed_same_step",
                payload=self._snapshot_dict(state),
            )
            return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

        completed = list(state.completed_steps_json or [])
        pending = list(state.pending_steps_json or [])
        if paused_idx not in completed:
            completed.append(paused_idx)
        if paused_idx in pending:
            pending.remove(paused_idx)

        state.completed_steps_json = completed
        state.pending_steps_json = pending
        state.last_completed_concept = paused_step["subtopic"]

        next_idx = paused_idx + 1
        if next_idx >= state.total_steps:
            # Resumed on the final step -> deliver closing summary and complete
            return await self._complete_lesson_internal(
                lesson,
                state,
                client_request_id,
                resume_note=(
                    f"Welcome back! Before your question(s), we wrapped up '{paused_step['subtopic']}', "
                    "which was the final step of this lesson."
                ),
            )

        next_step = state.curriculum_json[next_idx]
        state.current_step_index = next_idx
        state.current_subtopic = next_step["subtopic"]

        rag_sources = await self._retrieve_rag(
            user_id, lesson.topic_id, f"{lesson.topic.name} {next_step['subtopic']}"
        )
        ctx = self._build_step_context(lesson, state, next_step, rag_sources)
        ctx["paused_subtopic"] = paused_step["subtopic"]
        raw_ai = await self.ai.generate_resume_bridge(ctx)
        payload = self._normalize_payload(raw_ai, mode="resume_bridge", step=next_step, sources=rag_sources)

        self.validate_transition("RESUMING", "TEACHING")
        state.fsm_state = "TEACHING"
        state.current_explanation = payload["explanation"]
        lesson.status = "TEACHING"

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="resume_bridge",
            content=self._format_teacher_text(payload),
            step_index=next_idx,
            structured_payload=payload,
            sources=rag_sources,
        )
        self._save_ai_whiteboard(lesson.id, next_idx, next_step["title"], payload["whiteboard_commands"])
        self.lesson_repo.create_snapshot(
            lesson_id=lesson.id,
            fsm_state="TEACHING",
            step_index=next_idx,
            subtopic=next_step["subtopic"],
            reason="lesson_resumed",
            payload=self._snapshot_dict(state),
        )

        return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

    async def simplify_current_step(
        self, lesson_id: int, user_id: int, client_request_id: Optional[str] = None
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        if state.fsm_state != "TEACHING":
            raise InvalidStateTransitionError(
                f"Simplification requires active TEACHING state (currently '{state.fsm_state}')."
            )

        step = state.curriculum_json[state.current_step_index]
        ctx = self._build_step_context(lesson, state, step, [])
        ctx["current_explanation"] = state.current_explanation
        raw_ai = await self.ai.simplify_explanation(ctx)
        payload = self._normalize_payload(raw_ai, mode="simplification", step=step, sources=[])

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="simplification",
            content=self._format_teacher_text(payload),
            step_index=state.current_step_index,
            structured_payload=payload,
        )
        return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

    async def repeat_current_step(
        self, lesson_id: int, user_id: int, client_request_id: Optional[str] = None
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        if state.fsm_state != "TEACHING":
            raise InvalidStateTransitionError(
                f"Repeat requires active TEACHING state (currently '{state.fsm_state}')."
            )

        step = state.curriculum_json[state.current_step_index]
        raw_ai = await self.ai.generate_teaching_step(self._build_step_context(lesson, state, step, []))
        payload = self._normalize_payload(raw_ai, mode="teaching", step=step, sources=[])
        payload["resume_reminder"] = f"Let's review '{step['title']}' once more so every detail is crystal clear."

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="teaching",
            content=self._format_teacher_text(payload),
            step_index=state.current_step_index,
            structured_payload=payload,
        )
        return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

    async def evaluate_check_answer(
        self,
        lesson_id: int,
        user_id: int,
        student_answer: str,
        client_request_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None

        replay = self._check_idempotency(state, client_request_id)
        if replay is not None:
            return replay

        if state.fsm_state not in ("TEACHING", "WAITING_TO_RESUME"):
            raise InvalidStateTransitionError(
                f"Cannot evaluate quick-check answer in '{state.fsm_state}' state."
            )

        step = state.curriculum_json[state.current_step_index]
        last_teacher = next(
            (m for m in reversed(lesson.messages) if m.sender == "teacher" and m.structured_payload_json),
            None,
        )
        check_q = ""
        if last_teacher and last_teacher.structured_payload_json:
            check_q = str(last_teacher.structured_payload_json.get("check_question") or "")
        if not check_q:
            check_q = f"What is the main takeaway of {step['title']}?"

        expected = f"{step['learning_objective']} {state.current_explanation[:220]}".strip()
        eval_res = await self.ai.evaluate_short_answer(
            prompt=check_q,
            correct_answer=expected,
            student_answer=student_answer.strip(),
            context={
                "subject_name": lesson.topic.subject.name,
                "topic_name": lesson.topic.name,
                "learning_level": lesson.learning_level,
                "learning_objective": step["learning_objective"],
            },
        )
        is_correct = bool(eval_res.get("is_correct", False))
        why_wrong = str(eval_res.get("why_wrong") or "")
        hint = str(eval_res.get("hint") or "")
        feedback = str(eval_res.get("feedback") or "")

        attempt_number = sum(
            1
            for m in lesson.messages
            if m.message_type == "check_answer" and m.step_index == state.current_step_index
        ) + 1

        student_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="student",
            message_type="check_answer",
            content=student_answer.strip(),
            step_index=state.current_step_index,
        )

        retry_guidance = (
            f"{why_wrong} Hint: {hint}".strip()
            if not is_correct and (why_wrong or hint)
            else "Try answering again or ask Prof. Aria for a simpler hint."
        )

        payload = {
            "mode": "check_feedback",
            "subtopic": step["subtopic"],
            "step_index": state.current_step_index,
            "title": "Great Answer!" if is_correct else f"Attempt {attempt_number} — Let's Refine That",
            "explanation": feedback,
            "example_or_analogy": (
                "You're ready to move on to the Next Chapter or ask a doubt anytime."
                if is_correct
                else retry_guidance
            ),
            "check_question": "" if is_correct else check_q,
            "summary_point": "",
            "resume_reminder": "",
            "is_demo_mode": self.ai.is_demo_mode,
            "provider_name": self.ai.provider_name,
            "whiteboard_commands": [],
            "sources": [],
            "check_result": {
                "is_correct": is_correct,
                "score_awarded": float(eval_res.get("score_awarded", 0.0)),
                "why_wrong": why_wrong,
                "hint": hint,
                "can_retry": not is_correct,
                "attempt_number": attempt_number,
                "feedback": feedback,
            },
        }

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="check_feedback",
            content=feedback,
            step_index=state.current_step_index,
            structured_payload=payload,
        )
        res = self._finalize_turn(lesson, state, teacher_msg, student_msg, payload, client_request_id)
        res["check_result"] = payload["check_result"]
        return res

    async def complete_lesson(self, lesson_id: int, user_id: int) -> Dict[str, Any]:
        lesson = self._get_owned_lesson(lesson_id, user_id)
        state = lesson.state
        assert state is not None
        if state.fsm_state == "COMPLETED":
            return state.last_response_json or self._build_fallback_completed_payload(lesson, state)
        self.validate_transition(state.fsm_state, "COMPLETED")
        return await self._complete_lesson_internal(lesson, state, None)

    async def _complete_lesson_internal(
        self,
        lesson: Lesson,
        state: LessonState,
        client_request_id: Optional[str],
        resume_note: str = "",
    ) -> Dict[str, Any]:
        all_indices = [s["step_index"] for s in state.curriculum_json]
        state.completed_steps_json = all_indices
        state.pending_steps_json = []
        state.fsm_state = "COMPLETED"
        lesson.status = "COMPLETED"
        lesson.completed_at = utcnow()

        open_rec = self.lesson_repo.get_open_interruption(lesson.id)
        if open_rec is not None:
            open_rec.status = "resolved"
            open_rec.resolved_at = utcnow()

        last_step = state.curriculum_json[-1]
        completed_subtopics = [s["subtopic"] for s in state.curriculum_json]
        doubts = [r.question_text for r in lesson.interruptions]
        missed_checks: List[str] = []
        for m in lesson.messages:
            if m.message_type == "check_feedback" and m.structured_payload_json:
                chk = m.structured_payload_json.get("check_result") or {}
                if chk.get("is_correct") is False:
                    sub = m.structured_payload_json.get("subtopic") or ""
                    if sub and sub not in missed_checks:
                        missed_checks.append(sub)

        raw_summary = await self.ai.generate_lesson_summary(
            {
                "subject_name": lesson.topic.subject.name,
                "topic_name": lesson.topic.name,
                "learning_level": lesson.learning_level,
                "completed_subtopics": completed_subtopics,
                "doubts": doubts,
                "missed_checks": missed_checks,
            }
        )
        payload = self._normalize_payload(raw_summary, mode="summary", step=last_step, sources=[])
        if resume_note:
            payload["resume_reminder"] = resume_note

        teacher_msg = self.lesson_repo.add_message(
            lesson_id=lesson.id,
            sender="teacher",
            message_type="summary",
            content=self._format_teacher_text(payload),
            step_index=state.current_step_index,
            structured_payload=payload,
        )
        self._save_ai_whiteboard(
            lesson.id, state.current_step_index, payload["title"], payload["whiteboard_commands"]
        )
        self.lesson_repo.create_snapshot(
            lesson_id=lesson.id,
            fsm_state="COMPLETED",
            step_index=state.current_step_index,
            subtopic=state.current_subtopic,
            reason="lesson_completed",
            payload=self._snapshot_dict(state),
        )
        self._upsert_progress(user_id=lesson.user_id, topic_id=lesson.topic_id, completed_delta=1)
        return self._finalize_turn(lesson, state, teacher_msg, None, payload, client_request_id)

    def _build_fallback_completed_payload(self, lesson: Lesson, state: LessonState) -> Dict[str, Any]:
        return {
            "lesson_id": lesson.id,
            "fsm_state": "COMPLETED",
            "allowed_actions": ALLOWED_ACTIONS_BY_STATE["COMPLETED"],
            "state": self.serialize_state(state),
            "idempotent_replay": False,
        }

    def _finalize_turn(
        self,
        lesson: Lesson,
        state: LessonState,
        teacher_msg,
        student_msg,
        payload: Dict[str, Any],
        client_request_id: Optional[str],
    ) -> Dict[str, Any]:
        self.db.flush()
        response = {
            "lesson_id": lesson.id,
            "fsm_state": state.fsm_state,
            "allowed_actions": ALLOWED_ACTIONS_BY_STATE.get(state.fsm_state, []),
            "teacher_message": {
                "id": teacher_msg.id,
                "lesson_id": teacher_msg.lesson_id,
                "sender": teacher_msg.sender,
                "message_type": teacher_msg.message_type,
                "content": teacher_msg.content,
                "structured_payload_json": teacher_msg.structured_payload_json,
                "sources_json": teacher_msg.sources_json,
                "step_index": teacher_msg.step_index,
                "created_at": teacher_msg.created_at.isoformat(),
            },
            "student_message": (
                {
                    "id": student_msg.id,
                    "lesson_id": student_msg.lesson_id,
                    "sender": student_msg.sender,
                    "message_type": student_msg.message_type,
                    "content": student_msg.content,
                    "structured_payload_json": student_msg.structured_payload_json,
                    "sources_json": student_msg.sources_json,
                    "step_index": student_msg.step_index,
                    "created_at": student_msg.created_at.isoformat(),
                }
                if student_msg is not None
                else None
            ),
            "state": self.serialize_state(state),
            "structured_payload": payload,
            "idempotent_replay": False,
        }
        if client_request_id:
            state.last_request_id = client_request_id
            state.last_response_json = response
        self.db.commit()
        return response

    @staticmethod
    def _recent_history(lesson: Lesson) -> List[Dict[str, Any]]:
        return [
            {
                "sender": m.sender,
                "type": m.message_type,
                "content": m.content[:220],
            }
            for m in (lesson.messages or [])[-6:]
        ]

    def _build_step_context(
        self,
        lesson: Lesson,
        state: LessonState,
        step: Dict[str, Any],
        rag_sources: List[Dict[str, Any]],
    ) -> Dict[str, Any]:
        prior_msg = next(
            (m.content for m in lesson.messages if m.message_type == "diagnostic_answer"),
            "",
        )
        return {
            "subject_name": lesson.topic.subject.name,
            "topic_name": lesson.topic.name,
            "learning_level": lesson.learning_level,
            "step_index": step["step_index"],
            "total_steps": state.total_steps,
            "subtopic": step["subtopic"],
            "step_title": step["title"],
            "learning_objective": step["learning_objective"],
            "last_completed_concept": state.last_completed_concept,
            "prior_knowledge": prior_msg,
            "recent_history": self._recent_history(lesson),
            "rag_sources": rag_sources,
        }

    def _normalize_payload(
        self,
        raw: Dict[str, Any],
        mode: str,
        step: Dict[str, Any],
        sources: List[Dict[str, Any]],
    ) -> Dict[str, Any]:
        return {
            "mode": mode,
            "subtopic": step["subtopic"],
            "step_index": step["step_index"],
            "title": str(raw.get("title") or step["title"]),
            "explanation": str(raw.get("explanation") or ""),
            "example_or_analogy": str(raw.get("example_or_analogy") or ""),
            "check_question": str(raw.get("check_question") or ""),
            "summary_point": str(raw.get("summary_point") or ""),
            "resume_reminder": str(raw.get("resume_reminder") or ""),
            "is_demo_mode": self.ai.is_demo_mode,
            "provider_name": self.ai.provider_name,
            "whiteboard_commands": validate_whiteboard_commands(raw.get("whiteboard_commands", [])),
            "sources": sources,
        }

    @staticmethod
    def _format_teacher_text(payload: Dict[str, Any]) -> str:
        parts = []
        if payload.get("resume_reminder"):
            parts.append(payload["resume_reminder"])
        if payload.get("explanation"):
            parts.append(payload["explanation"])
        if payload.get("example_or_analogy"):
            parts.append(f"Example: {payload['example_or_analogy']}")
        if payload.get("check_question"):
            parts.append(f"Check: {payload['check_question']}")
        return "\n\n".join(parts)

    async def _retrieve_rag(self, user_id: int, topic_id: int, query: str) -> List[Dict[str, Any]]:
        res = await self.rag.search(user_id=user_id, query=query, topic_id=topic_id, top_k=3)
        return res["results"] if res["sufficient_context"] else []

    def _save_ai_whiteboard(
        self, lesson_id: int, step_index: int, title: str, commands: List[Dict[str, Any]]
    ) -> None:
        if not commands:
            return
        self.db.add(
            WhiteboardSnapshot(
                lesson_id=lesson_id,
                step_index=step_index,
                title=title[:200],
                student_strokes_json=[],
                ai_commands_json=commands,
            )
        )

    def _upsert_progress(
        self,
        user_id: int,
        topic_id: int,
        started_delta: int = 0,
        completed_delta: int = 0,
        interruption_delta: int = 0,
    ) -> None:
        from sqlalchemy import select

        prog = self.db.scalar(
            select(StudentProgress).where(
                StudentProgress.user_id == user_id,
                StudentProgress.topic_id == topic_id,
            )
        )
        if prog is None:
            prog = StudentProgress(user_id=user_id, topic_id=topic_id, mastery_status="in_progress")
            self.db.add(prog)
            self.db.flush()

        prog.lessons_started += started_delta
        prog.lessons_completed += completed_delta
        prog.interruption_count += interruption_delta
        prog.last_activity_at = utcnow()
        if prog.lessons_completed > 0 and prog.mastery_status == "not_started":
            prog.mastery_status = "practicing"
        elif prog.lessons_started > 0 and prog.mastery_status == "not_started":
            prog.mastery_status = "in_progress"

    @staticmethod
    def _snapshot_dict(state: LessonState) -> Dict[str, Any]:
        return {
            "fsm_state": state.fsm_state,
            "current_subtopic": state.current_subtopic,
            "current_step_index": state.current_step_index,
            "total_steps": state.total_steps,
            "completed_steps": list(state.completed_steps_json or []),
            "pending_steps": list(state.pending_steps_json or []),
            "last_completed_concept": state.last_completed_concept,
        }

    @staticmethod
    def serialize_state(state: LessonState) -> Dict[str, Any]:
        return {
            "fsm_state": state.fsm_state,
            "curriculum": state.curriculum_json,
            "current_subtopic": state.current_subtopic,
            "current_step_index": state.current_step_index,
            "total_steps": state.total_steps,
            "completed_steps": list(state.completed_steps_json or []),
            "pending_steps": list(state.pending_steps_json or []),
            "last_completed_concept": state.last_completed_concept,
            "current_explanation": state.current_explanation,
            "updated_at": state.updated_at.isoformat(),
        }
