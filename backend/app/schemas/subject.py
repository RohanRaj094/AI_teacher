"""Subject and Topic schemas."""

from typing import List

from pydantic import BaseModel


class TopicSummary(BaseModel):
    id: int
    subject_id: int
    slug: str
    name: str
    description: str
    estimated_minutes: int
    default_objectives_json: List[str]
    sort_order: int

    model_config = {"from_attributes": True}


class SubjectSummary(BaseModel):
    id: int
    slug: str
    name: str
    description: str
    icon_name: str
    sort_order: int
    topic_count: int = 0


class SubjectDetail(SubjectSummary):
    topics: List[TopicSummary] = []
