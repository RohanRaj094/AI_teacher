"""Lessons CRUD and progress endpoints."""

from typing import List, Optional

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.exceptions import EntityNotFoundError, ForbiddenError
from app.database.session import get_db
from app.models.lesson import Lesson
from app.models.user import User
from app.repositories.lesson_repo import LessonRepository
from app.schemas.lesson import (
    ConversationMessageResponse,
    CreateLessonRequest,
    InterruptionRecordResponse,
    LessonDetailResponse,
    LessonProgressResponse,
    LessonSnapshotResponse,
    LessonStateResponse,
    LessonSummaryResponse,
)
from app.schemas.whiteboard import WhiteboardSnapshotResponse
from app.services.lesson.lesson_state_engine import LessonStateEngine

router = APIRouter(prefix="/lessons", tags=["Lessons"])


def _to_detail_response(lesson: Lesson) -> LessonDetailResponse:
    state = lesson.state
    assert state is not None
    latest_wb = lesson.whiteboard_snapshots[-1] if lesson.whiteboard_snapshots else None
    return LessonDetailResponse(
        id=lesson.id,
        user_id=lesson.user_id,
        topic_id=lesson.topic_id,
        topic_name=lesson.topic.name,
        subject_name=lesson.topic.subject.name,
        learning_level=lesson.learning_level,
        title=lesson.title,
        status=lesson.status,
        started_at=lesson.started_at,
        completed_at=lesson.completed_at,
        updated_at=lesson.updated_at,
        state=LessonStateResponse(
            fsm_state=state.fsm_state,
            curriculum=state.curriculum_json,
            current_subtopic=state.current_subtopic,
            current_step_index=state.current_step_index,
            total_steps=state.total_steps,
            completed_steps=state.completed_steps_json,
            pending_steps=state.pending_steps_json,
            last_completed_concept=state.last_completed_concept,
            current_explanation=state.current_explanation,
            updated_at=state.updated_at,
        ),
        messages=[ConversationMessageResponse.model_validate(m) for m in lesson.messages],
        interruptions=[InterruptionRecordResponse.model_validate(i) for i in lesson.interruptions],
        latest_whiteboard=WhiteboardSnapshotResponse.model_validate(latest_wb) if latest_wb else None,
    )


@router.post("", response_model=LessonDetailResponse, status_code=201)
async def create_lesson(
    req: CreateLessonRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> LessonDetailResponse:
    engine = LessonStateEngine(db)
    lesson = await engine.create_lesson(
        user_id=current_user.id,
        topic_id=req.topic_id,
        learning_level=req.learning_level,
    )
    return _to_detail_response(lesson)


@router.get("", response_model=List[LessonSummaryResponse])
def list_lessons(
    status: Optional[str] = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[LessonSummaryResponse]:
    lessons = LessonRepository(db).list_user_lessons(current_user.id, status=status)
    return [
        LessonSummaryResponse(
            id=l.id,
            topic_id=l.topic_id,
            topic_name=l.topic.name,
            subject_name=l.topic.subject.name,
            learning_level=l.learning_level,
            title=l.title,
            status=l.status,
            current_step_index=l.state.current_step_index if l.state else 0,
            total_steps=l.state.total_steps if l.state else 0,
            current_subtopic=l.state.current_subtopic if l.state else "",
            interruption_count=len(l.interruptions),
            started_at=l.started_at,
            completed_at=l.completed_at,
            updated_at=l.updated_at,
        )
        for l in lessons
    ]


@router.get("/{lesson_id}", response_model=LessonDetailResponse)
def get_lesson(
    lesson_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> LessonDetailResponse:
    lesson = LessonRepository(db).get_lesson_detail(lesson_id)
    if lesson is None:
        raise EntityNotFoundError(f"Lesson {lesson_id} not found.")
    if lesson.user_id != current_user.id:
        raise ForbiddenError("You do not have access to this lesson.")
    return _to_detail_response(lesson)


@router.get("/{lesson_id}/progress", response_model=LessonProgressResponse)
def get_lesson_progress(
    lesson_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> LessonProgressResponse:
    lesson = LessonRepository(db).get_lesson_detail(lesson_id)
    if lesson is None:
        raise EntityNotFoundError(f"Lesson {lesson_id} not found.")
    if lesson.user_id != current_user.id:
        raise ForbiddenError("You do not have access to this lesson.")
    state = lesson.state
    assert state is not None
    total = max(1, state.total_steps)
    pct = round((len(state.completed_steps_json) / total) * 100.0, 1)
    return LessonProgressResponse(
        lesson_id=lesson.id,
        fsm_state=state.fsm_state,
        completion_percentage=pct,
        completed_steps=list(state.completed_steps_json),
        pending_steps=list(state.pending_steps_json),
        snapshots=[LessonSnapshotResponse.model_validate(s) for s in lesson.snapshots],
        interruptions=[InterruptionRecordResponse.model_validate(i) for i in lesson.interruptions],
    )


@router.post("/{lesson_id}/complete")
async def complete_lesson(
    lesson_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    engine = LessonStateEngine(db)
    return await engine.complete_lesson(lesson_id=lesson_id, user_id=current_user.id)
