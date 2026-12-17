"""Subjects and Topics discovery routes."""

from typing import List

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.exceptions import EntityNotFoundError
from app.database.session import get_db
from app.repositories.subject_repo import SubjectRepository
from app.schemas.subject import SubjectDetail, SubjectSummary, TopicSummary

router = APIRouter(prefix="/subjects", tags=["Subjects & Topics"])


@router.get("", response_model=List[SubjectSummary])
def list_subjects(db: Session = Depends(get_db)) -> List[SubjectSummary]:
    rows = SubjectRepository(db).list_subjects()
    return [
        SubjectSummary(
            id=subject.id,
            slug=subject.slug,
            name=subject.name,
            description=subject.description,
            icon_name=subject.icon_name,
            sort_order=subject.sort_order,
            topic_count=topic_count,
        )
        for subject, topic_count in rows
    ]


@router.get("/{subject_id}/topics", response_model=List[TopicSummary])
def list_topics_by_subject(subject_id: int, db: Session = Depends(get_db)) -> List[TopicSummary]:
    repo = SubjectRepository(db)
    subject = repo.get_subject_with_topics(subject_id)
    if subject is None:
        raise EntityNotFoundError(f"Subject {subject_id} not found.")
    return [TopicSummary.model_validate(t) for t in subject.topics]


@router.get("/topics/{topic_id}", response_model=TopicSummary)
def get_topic(topic_id: int, db: Session = Depends(get_db)) -> TopicSummary:
    topic = SubjectRepository(db).get_topic(topic_id)
    if topic is None:
        raise EntityNotFoundError(f"Topic {topic_id} not found.")
    return TopicSummary.model_validate(topic)


@router.get("/{subject_id}", response_model=SubjectDetail)
def get_subject_detail(subject_id: int, db: Session = Depends(get_db)) -> SubjectDetail:
    subject = SubjectRepository(db).get_subject_with_topics(subject_id)
    if subject is None:
        raise EntityNotFoundError(f"Subject {subject_id} not found.")
    return SubjectDetail(
        id=subject.id,
        slug=subject.slug,
        name=subject.name,
        description=subject.description,
        icon_name=subject.icon_name,
        sort_order=subject.sort_order,
        topic_count=len(subject.topics),
        topics=[TopicSummary.model_validate(t) for t in subject.topics],
    )
