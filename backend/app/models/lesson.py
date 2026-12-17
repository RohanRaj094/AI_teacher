"""Lesson, LessonState, LessonStateSnapshot, ConversationMessage, and InterruptionRecord models."""

from datetime import datetime
from typing import List, Optional

from sqlalchemy import JSON, DateTime, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, utcnow


class Lesson(Base):
    """A student's lesson session for a topic and learning level."""

    __tablename__ = "lessons"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    topic_id: Mapped[int] = mapped_column(ForeignKey("topics.id", ondelete="CASCADE"), index=True, nullable=False)
    learning_level: Mapped[str] = mapped_column(String(32), default="Beginner", nullable=False)
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    status: Mapped[str] = mapped_column(String(32), default="IDLE", index=True, nullable=False)
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    completed_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False
    )

    user: Mapped["User"] = relationship(back_populates="lessons")
    topic: Mapped["Topic"] = relationship(back_populates="lessons")
    state: Mapped[Optional["LessonState"]] = relationship(
        back_populates="lesson", uselist=False, cascade="all, delete-orphan"
    )
    snapshots: Mapped[List["LessonStateSnapshot"]] = relationship(
        back_populates="lesson", cascade="all, delete-orphan", order_by="LessonStateSnapshot.id"
    )
    messages: Mapped[List["ConversationMessage"]] = relationship(
        back_populates="lesson", cascade="all, delete-orphan", order_by="ConversationMessage.id"
    )
    interruptions: Mapped[List["InterruptionRecord"]] = relationship(
        back_populates="lesson", cascade="all, delete-orphan", order_by="InterruptionRecord.id"
    )
    whiteboard_snapshots: Mapped[List["WhiteboardSnapshot"]] = relationship(
        back_populates="lesson", cascade="all, delete-orphan", order_by="WhiteboardSnapshot.id"
    )


class LessonState(Base):
    """Authoritative interruption-aware state machine record for a lesson."""

    __tablename__ = "lesson_states"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    lesson_id: Mapped[int] = mapped_column(
        ForeignKey("lessons.id", ondelete="CASCADE"), unique=True, index=True, nullable=False
    )
    fsm_state: Mapped[str] = mapped_column(String(32), default="IDLE", index=True, nullable=False)
    curriculum_json: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    current_subtopic: Mapped[str] = mapped_column(String(200), default="", nullable=False)
    current_step_index: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    total_steps: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    completed_steps_json: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    pending_steps_json: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    last_completed_concept: Mapped[str] = mapped_column(String(255), default="", nullable=False)
    current_explanation: Mapped[str] = mapped_column(Text, default="", nullable=False)
    last_request_id: Mapped[Optional[str]] = mapped_column(String(128), nullable=True)
    last_response_json: Mapped[Optional[dict]] = mapped_column(JSON, nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False
    )

    lesson: Mapped["Lesson"] = relationship(back_populates="state")


class LessonStateSnapshot(Base):
    """Immutable checkpoint log for recovery and academic evaluation."""

    __tablename__ = "lesson_state_snapshots"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    lesson_id: Mapped[int] = mapped_column(ForeignKey("lessons.id", ondelete="CASCADE"), index=True, nullable=False)
    fsm_state: Mapped[str] = mapped_column(String(32), nullable=False)
    step_index: Mapped[int] = mapped_column(Integer, nullable=False)
    subtopic: Mapped[str] = mapped_column(String(200), default="", nullable=False)
    snapshot_reason: Mapped[str] = mapped_column(String(80), nullable=False)
    state_payload_json: Mapped[dict] = mapped_column(JSON, default=dict, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    lesson: Mapped["Lesson"] = relationship(back_populates="snapshots")


class ConversationMessage(Base):
    """Structured message exchanged during teaching or interruption handling."""

    __tablename__ = "conversation_messages"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    lesson_id: Mapped[int] = mapped_column(ForeignKey("lessons.id", ondelete="CASCADE"), index=True, nullable=False)
    sender: Mapped[str] = mapped_column(String(24), nullable=False)  # student | teacher | system
    message_type: Mapped[str] = mapped_column(String(32), default="teaching", nullable=False)
    content: Mapped[str] = mapped_column(Text, nullable=False)
    structured_payload_json: Mapped[Optional[dict]] = mapped_column(JSON, nullable=True)
    sources_json: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    step_index: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    lesson: Mapped["Lesson"] = relationship(back_populates="messages")


class InterruptionRecord(Base):
    """Tracks each interruption episode, paused position, and follow-up count."""

    __tablename__ = "interruption_records"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    lesson_id: Mapped[int] = mapped_column(ForeignKey("lessons.id", ondelete="CASCADE"), index=True, nullable=False)
    paused_subtopic: Mapped[str] = mapped_column(String(200), nullable=False)
    paused_step_index: Mapped[int] = mapped_column(Integer, nullable=False)
    question_text: Mapped[str] = mapped_column(Text, nullable=False)
    answer_text: Mapped[str] = mapped_column(Text, default="", nullable=False)
    followup_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    status: Mapped[str] = mapped_column(String(24), default="open", nullable=False)  # open | resolved
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    resolved_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)

    lesson: Mapped["Lesson"] = relationship(back_populates="interruptions")
