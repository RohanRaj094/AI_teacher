"""AI Teacher structured interaction and teaching turn schemas."""

from typing import Any, Dict, List, Optional

from pydantic import BaseModel, Field

from app.schemas.lesson import ConversationMessageResponse, LessonStateResponse
from app.schemas.whiteboard import AIWhiteboardCommand


class TeacherActionRequest(BaseModel):
    client_request_id: Optional[str] = Field(default=None, max_length=128)
    prior_knowledge: Optional[str] = Field(default=None, max_length=1000)
    stay_on_step: bool = False


class InterruptQuestionRequest(BaseModel):
    question: str = Field(..., min_length=1, max_length=2000)
    client_request_id: Optional[str] = Field(default=None, max_length=128)
    topic_id: Optional[int] = None


class FollowupQuestionRequest(BaseModel):
    question: str = Field(..., min_length=1, max_length=2000)
    client_request_id: Optional[str] = Field(default=None, max_length=128)


class CheckAnswerRequest(BaseModel):
    answer: str = Field(..., min_length=1, max_length=2000)
    client_request_id: Optional[str] = Field(default=None, max_length=128)


class StructuredTeachingPayload(BaseModel):
    mode: str  # teaching | interruption_answer | followup_answer | resume_bridge | simplification | summary
    subtopic: str
    step_index: int
    title: str
    explanation: str
    example_or_analogy: str = ""
    check_question: str = ""
    summary_point: str = ""
    resume_reminder: str = ""
    is_demo_mode: bool = True
    provider_name: str = "demo"
    whiteboard_commands: List[AIWhiteboardCommand] = []
    sources: List[Dict[str, Any]] = []


class TeacherTurnResponse(BaseModel):
    lesson_id: int
    fsm_state: str
    allowed_actions: List[str]
    teacher_message: ConversationMessageResponse
    student_message: Optional[ConversationMessageResponse] = None
    state: LessonStateResponse
    structured_payload: StructuredTeachingPayload
    idempotent_replay: bool = False
