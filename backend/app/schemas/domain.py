"""Voice, Document/RAG, Quiz, and Progress schemas."""

from datetime import datetime
from typing import Any, Dict, List, Literal, Optional

from pydantic import BaseModel, Field


class VoiceCapabilitiesResponse(BaseModel):
    stt_provider: str
    tts_provider: str
    stt_available: bool
    tts_available: bool
    fallback_mode: bool
    message: str


class TTSRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=4000)
    rate: int = Field(default=0, ge=-5, le=5)


class TTSResponse(BaseModel):
    mode: str  # audio_base64 | client_tts
    mime_type: Optional[str] = None
    audio_base64: Optional[str] = None
    text: str
    provider: str


class STTResponse(BaseModel):
    transcript: str
    provider: str
    fallback_used: bool = False
    message: str = ""


class DocumentResponse(BaseModel):
    id: int
    topic_id: Optional[int] = None
    original_filename: str
    file_size_bytes: int
    mime_type: str
    page_count: int
    chunk_count: int
    status: str
    created_at: datetime

    model_config = {"from_attributes": True}


class DocumentSearchRequest(BaseModel):
    query: str = Field(..., min_length=2, max_length=1000)
    topic_id: Optional[int] = None
    top_k: int = Field(default=4, ge=1, le=10)


class RetrievedChunkResult(BaseModel):
    document_id: int
    document_name: str
    page_number: int
    chunk_index: int
    score: float
    content: str


class DocumentSearchResponse(BaseModel):
    query: str
    sufficient_context: bool
    results: List[RetrievedChunkResult]
    message: str


class GenerateQuizRequest(BaseModel):
    topic_id: int
    lesson_id: Optional[int] = None
    difficulty: Literal["Beginner", "Intermediate", "Advanced"] = "Beginner"
    num_questions: int = Field(default=5, ge=3, le=10)


class QuizQuestionPublic(BaseModel):
    id: int
    question_index: int
    question_type: str
    prompt: str
    options_json: List[str]
    hint: str

    model_config = {"from_attributes": True}


class QuizPublicResponse(BaseModel):
    id: int
    topic_id: int
    lesson_id: Optional[int] = None
    title: str
    difficulty: str
    total_questions: int
    created_at: datetime
    questions: List[QuizQuestionPublic]

    model_config = {"from_attributes": True}


class SubmitQuizRequest(BaseModel):
    answers: Dict[int, str]


class QuestionEvaluation(BaseModel):
    question_id: int
    question_index: int
    prompt: str
    student_answer: str
    correct_answer: str
    is_correct: bool
    score_awarded: float
    explanation: str


class QuizAttemptResponse(BaseModel):
    id: int
    quiz_id: int
    score: float
    max_score: float
    accuracy_pct: float
    submitted_at: datetime
    feedback_json: List[QuestionEvaluation]

    model_config = {"from_attributes": True}


class TopicProgressItem(BaseModel):
    topic_id: int
    topic_name: str
    subject_name: str
    lessons_started: int
    lessons_completed: int
    best_quiz_accuracy: float
    latest_quiz_accuracy: float
    quiz_attempts_count: int
    interruption_count: int
    is_weak_topic: bool
    mastery_status: str
    recommendation: str


class DashboardResponse(BaseModel):
    student_name: str
    preferred_level: str
    total_subjects: int
    lessons_started: int
    lessons_completed: int
    lesson_completion_rate: float
    total_quiz_attempts: int
    average_quiz_accuracy: float
    total_interruptions_handled: int
    uploaded_documents_count: int
    recent_lessons: List[Dict[str, Any]]
    weak_topics: List[TopicProgressItem]
    topic_progress: List[TopicProgressItem]
    recent_quiz_attempts: List[Dict[str, Any]]
