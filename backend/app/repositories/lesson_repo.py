"""Lesson, LessonState, Snapshot, Message, and Interruption repository."""

from typing import List, Optional

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.models.lesson import (
    ConversationMessage,
    InterruptionRecord,
    Lesson,
    LessonState,
    LessonStateSnapshot,
)
from app.models.subject import Topic


class LessonRepository:
    def __init__(self, db: Session) -> None:
        self.db = db

    def create_lesson_with_state(
        self,
        user_id: int,
        topic_id: int,
        learning_level: str,
        title: str,
        curriculum: list[dict],
    ) -> Lesson:
        lesson = Lesson(
            user_id=user_id,
            topic_id=topic_id,
            learning_level=learning_level,
            title=title,
            status="IDLE",
        )
        self.db.add(lesson)
        self.db.flush()

        first_subtopic = curriculum[0]["subtopic"] if curriculum else title
        pending_indices = [step["step_index"] for step in curriculum]

        state = LessonState(
            lesson_id=lesson.id,
            fsm_state="IDLE",
            curriculum_json=curriculum,
            current_subtopic=first_subtopic,
            current_step_index=0,
            total_steps=len(curriculum),
            completed_steps_json=[],
            pending_steps_json=pending_indices,
            last_completed_concept="",
            current_explanation="",
        )
        self.db.add(state)
        self.db.flush()

        self.create_snapshot(
            lesson_id=lesson.id,
            fsm_state="IDLE",
            step_index=0,
            subtopic=first_subtopic,
            reason="lesson_created",
            payload={
                "total_steps": len(curriculum),
                "completed_steps": [],
                "pending_steps": pending_indices,
            },
        )

        self.db.commit()
        return self.get_lesson_detail(lesson.id)  # type: ignore[return-value]

    def get_lesson_detail(self, lesson_id: int) -> Optional[Lesson]:
        stmt = (
            select(Lesson)
            .options(
                selectinload(Lesson.topic).selectinload(Topic.subject),
                selectinload(Lesson.state),
                selectinload(Lesson.messages),
                selectinload(Lesson.interruptions),
                selectinload(Lesson.snapshots),
                selectinload(Lesson.whiteboard_snapshots),
            )
            .where(Lesson.id == lesson_id)
        )
        return self.db.scalar(stmt)

    def list_user_lessons(self, user_id: int, status: Optional[str] = None) -> List[Lesson]:
        stmt = (
            select(Lesson)
            .options(
                selectinload(Lesson.topic).selectinload(Topic.subject),
                selectinload(Lesson.state),
                selectinload(Lesson.interruptions),
            )
            .where(Lesson.user_id == user_id)
            .order_by(Lesson.updated_at.desc(), Lesson.id.desc())
        )
        if status:
            stmt = stmt.where(Lesson.status == status)
        return list(self.db.scalars(stmt).all())

    def add_message(
        self,
        lesson_id: int,
        sender: str,
        message_type: str,
        content: str,
        step_index: int,
        structured_payload: Optional[dict] = None,
        sources: Optional[list] = None,
    ) -> ConversationMessage:
        msg = ConversationMessage(
            lesson_id=lesson_id,
            sender=sender,
            message_type=message_type,
            content=content,
            step_index=step_index,
            structured_payload_json=structured_payload,
            sources_json=sources or [],
        )
        self.db.add(msg)
        self.db.flush()
        return msg

    def create_snapshot(
        self,
        lesson_id: int,
        fsm_state: str,
        step_index: int,
        subtopic: str,
        reason: str,
        payload: dict,
    ) -> LessonStateSnapshot:
        snap = LessonStateSnapshot(
            lesson_id=lesson_id,
            fsm_state=fsm_state,
            step_index=step_index,
            subtopic=subtopic,
            snapshot_reason=reason,
            state_payload_json=payload,
        )
        self.db.add(snap)
        self.db.flush()
        return snap

    def create_interruption(
        self,
        lesson_id: int,
        paused_subtopic: str,
        paused_step_index: int,
        question_text: str,
        answer_text: str,
    ) -> InterruptionRecord:
        record = InterruptionRecord(
            lesson_id=lesson_id,
            paused_subtopic=paused_subtopic,
            paused_step_index=paused_step_index,
            question_text=question_text,
            answer_text=answer_text,
            followup_count=0,
            status="open",
        )
        self.db.add(record)
        self.db.flush()
        return record

    def get_open_interruption(self, lesson_id: int) -> Optional[InterruptionRecord]:
        stmt = (
            select(InterruptionRecord)
            .where(
                InterruptionRecord.lesson_id == lesson_id,
                InterruptionRecord.status == "open",
            )
            .order_by(InterruptionRecord.id.desc())
        )
        return self.db.scalar(stmt)
