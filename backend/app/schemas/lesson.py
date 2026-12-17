"""Lesson, state machine, conversation, and interruption schemas."""

from datetime import datetime
from typing import Any, Dict, List, Literal, Optional

from pydantic import BaseModel, Field

from app.schemas.whiteboard import WhiteboardSnapshotResponse

FSMStateType = Literal[
    "IDLE",
    "TEACHING",
    "INTERRUPTED",
    "ANSWERING_QUESTION",
    "WAITING_TO_RESUME",
    "RESUMING",
    "COMPLETED",
]


class CreateLessonRequest(BaseModel):
    topic_id: int
    learning_level: Literal["Beginner", "Intermediate", "Advanced"] = "Beginner"


class CurriculumStep(BaseModel):
    step_index: int
    subtopic: str
    title: str
    learning_objective: str
    key_terms: List[str] = []


class LessonStateResponse(BaseModel):
    fsm_state: str
    curriculum: List[CurriculumStep]
    current_subtopic: str
    current_step_index: int
    total_steps: int
    completed_steps: List[int]
    pending_steps: List[int]
    last_completed_concept: str
    current_explanation: str
    updated_at: datetime


class ConversationMessageResponse(BaseModel):
    id: int
    lesson_id: int
    sender: str
    message_type: str
    content: str
    structured_payload_json: Optional[Dict[str, Any]] = None
    sources_json: List[Dict[str, Any]] = []
    step_index: int
    created_at: datetime

    model_config = {"from_attributes": True}


class InterruptionRecordResponse(BaseModel):
    id: int
    lesson_id: int
    paused_subtopic: str
    paused_step_index: int
    question_text: str
    answer_text: str
    followup_count: int
    status: str
    created_at: datetime
    resolved_at: Optional[datetime] = None

    model_config = {"from_attributes": True}


class LessonSummaryResponse(BaseModel):
    id: int
    topic_id: int
    topic_name: str
    subject_name: str
    learning_level: str
    title: str
    status: str
    current_step_index: int
    total_steps: int
    current_subtopic: str
    interruption_count: int
    started_at: datetime
    completed_at: Optional[datetime] = None
    updated_at: datetime


class LessonDetailResponse(BaseModel):
    id: int
    user_id: int
    topic_id: int
    topic_name: str
    subject_name: str
    learning_level: str
    title: str
    status: str
    started_at: datetime
    completed_at: Optional[datetime] = None
    updated_at: datetime
    state: LessonStateResponse
    messages: List[ConversationMessageResponse]
    interruptions: List[InterruptionRecordResponse]
    latest_whiteboard: Optional[WhiteboardSnapshotResponse] = None


class LessonSnapshotResponse(BaseModel):
    id: int
    lesson_id: int
    fsm_state: str
    step_index: int
    subtopic: str
    snapshot_reason: str
    state_payload_json: Dict[str, Any]
    created_at: datetime

    model_config = {"from_attributes": True}


class LessonProgressResponse(BaseModel):
    lesson_id: int
    fsm_state: str
    completion_percentage: float
    completed_steps: List[int]
    pending_steps: List[int]
    snapshots: List[LessonSnapshotResponse]
    interruptions: List[InterruptionRecordResponse]
