"""Student learning progress and analytics routes."""

from typing import List

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.database.session import get_db
from app.models.user import User
from app.schemas.domain import DashboardResponse, TopicProgressItem
from app.services.progress.progress_service import ProgressService

router = APIRouter(prefix="/progress", tags=["Learning Progress"])


@router.get("/dashboard", response_model=DashboardResponse)
def get_dashboard(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DashboardResponse:
    return DashboardResponse(**ProgressService(db).get_dashboard(current_user))


@router.get("/weak-topics", response_model=List[TopicProgressItem])
def get_weak_topics(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[TopicProgressItem]:
    items = ProgressService(db).get_topic_progress_list(current_user.id)
    return [TopicProgressItem(**item) for item in items if item["is_weak_topic"]]


@router.get("/summary", response_model=List[TopicProgressItem])
def get_progress_summary(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[TopicProgressItem]:
    items = ProgressService(db).get_topic_progress_list(current_user.id)
    return [TopicProgressItem(**item) for item in items]
