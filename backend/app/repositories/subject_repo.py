"""Subject and Topic data access repository."""

from typing import List, Optional

from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app.models.subject import Subject, Topic


class SubjectRepository:
    def __init__(self, db: Session) -> None:
        self.db = db

    def list_subjects(self) -> List[tuple[Subject, int]]:
        stmt = (
            select(Subject, func.count(Topic.id))
            .outerjoin(Topic, Topic.subject_id == Subject.id)
            .group_by(Subject.id)
            .order_by(Subject.sort_order, Subject.id)
        )
        return list(self.db.execute(stmt).all())

    def get_subject_with_topics(self, subject_id: int) -> Optional[Subject]:
        stmt = select(Subject).options(selectinload(Subject.topics)).where(Subject.id == subject_id)
        return self.db.scalar(stmt)

    def list_topics_by_subject(self, subject_id: int) -> List[Topic]:
        stmt = select(Topic).where(Topic.subject_id == subject_id).order_by(Topic.sort_order, Topic.id)
        return list(self.db.scalars(stmt).all())

    def get_topic(self, topic_id: int) -> Optional[Topic]:
        stmt = select(Topic).options(selectinload(Topic.subject)).where(Topic.id == topic_id)
        return self.db.scalar(stmt)
