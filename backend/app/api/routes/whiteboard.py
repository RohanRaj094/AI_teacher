"""Interactive whiteboard snapshot routes."""

from typing import List

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.exceptions import EntityNotFoundError, ForbiddenError
from app.database.session import get_db
from app.models.lesson import Lesson
from app.models.progress import WhiteboardSnapshot
from app.models.user import User
from app.schemas.whiteboard import SaveWhiteboardRequest, WhiteboardSnapshotResponse

router = APIRouter(prefix="/whiteboard", tags=["Interactive Whiteboard"])


def _verify_lesson_owner(db: Session, lesson_id: int, user_id: int) -> Lesson:
    lesson = db.get(Lesson, lesson_id)
    if lesson is None:
        raise EntityNotFoundError(f"Lesson {lesson_id} not found.")
    if lesson.user_id != user_id:
        raise ForbiddenError("You do not have access to this lesson's whiteboard.")
    return lesson


@router.get("/lessons/{lesson_id}", response_model=WhiteboardSnapshotResponse | None)
def get_latest_whiteboard(
    lesson_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> WhiteboardSnapshotResponse | None:
    _verify_lesson_owner(db, lesson_id, current_user.id)
    snap = db.scalar(
        select(WhiteboardSnapshot)
        .where(WhiteboardSnapshot.lesson_id == lesson_id)
        .order_by(WhiteboardSnapshot.id.desc())
    )
    return WhiteboardSnapshotResponse.model_validate(snap) if snap else None


@router.post("/lessons/{lesson_id}", response_model=WhiteboardSnapshotResponse, status_code=201)
def save_whiteboard(
    lesson_id: int,
    req: SaveWhiteboardRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> WhiteboardSnapshotResponse:
    _verify_lesson_owner(db, lesson_id, current_user.id)
    snap = WhiteboardSnapshot(
        lesson_id=lesson_id,
        step_index=req.step_index,
        title=req.title,
        student_strokes_json=req.student_strokes,
        ai_commands_json=[cmd.model_dump(exclude_none=True) for cmd in req.ai_commands],
    )
    db.add(snap)
    db.commit()
    db.refresh(snap)
    return WhiteboardSnapshotResponse.model_validate(snap)


@router.get("/lessons/{lesson_id}/snapshots", response_model=List[WhiteboardSnapshotResponse])
def list_whiteboard_snapshots(
    lesson_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[WhiteboardSnapshotResponse]:
    _verify_lesson_owner(db, lesson_id, current_user.id)
    snaps = list(
        db.scalars(
            select(WhiteboardSnapshot)
            .where(WhiteboardSnapshot.lesson_id == lesson_id)
            .order_by(WhiteboardSnapshot.id.desc())
        ).all()
    )
    return [WhiteboardSnapshotResponse.model_validate(s) for s in snaps]
