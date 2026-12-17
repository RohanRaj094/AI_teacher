"""StudentProgress and WhiteboardSnapshot ORM models."""

from datetime import datetime

from sqlalchemy import JSON, Boolean, DateTime, Float, ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base, utcnow


class StudentProgress(Base):
    """Aggregated topic-level mastery and weak-topic tracking per student."""

    __tablename__ = "student_progress"
    __table_args__ = (UniqueConstraint("user_id", "topic_id", name="uq_student_topic_progress"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    topic_id: Mapped[int] = mapped_column(ForeignKey("topics.id", ondelete="CASCADE"), index=True, nullable=False)
    lessons_started: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    lessons_completed: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    best_quiz_accuracy: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    latest_quiz_accuracy: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    quiz_attempts_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    interruption_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    is_weak_topic: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    mastery_status: Mapped[str] = mapped_column(String(32), default="not_started", nullable=False)
    last_activity_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)

    user: Mapped["User"] = relationship(back_populates="progress_records")
    topic: Mapped["Topic"] = relationship(back_populates="progress_records")


class WhiteboardSnapshot(Base):
    """Interactive digital whiteboard snapshot linked to a lesson and teaching step."""

    __tablename__ = "whiteboard_snapshots"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, index=True)
    lesson_id: Mapped[int] = mapped_column(ForeignKey("lessons.id", ondelete="CASCADE"), index=True, nullable=False)
    step_index: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    title: Mapped[str] = mapped_column(String(200), default="Lesson Whiteboard", nullable=False)
    student_strokes_json: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    ai_commands_json: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False
    )

    lesson: Mapped["Lesson"] = relationship(back_populates="whiteboard_snapshots")
