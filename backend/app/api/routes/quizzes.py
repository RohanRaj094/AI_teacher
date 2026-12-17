"""Quiz generation, submission, and assessment routes."""

from typing import List

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.database.session import get_db
from app.models.user import User
from app.schemas.domain import (
    GenerateQuizRequest,
    QuizAttemptResponse,
    QuizPublicResponse,
    SubmitQuizRequest,
)
from app.services.assessment.quiz_service import QuizService

router = APIRouter(prefix="/quizzes", tags=["Quizzes & Assessment"])


@router.post("/generate", response_model=QuizPublicResponse, status_code=201)
async def generate_quiz(
    req: GenerateQuizRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> QuizPublicResponse:
    quiz = await QuizService(db).generate_quiz(
        user_id=current_user.id,
        topic_id=req.topic_id,
        difficulty=req.difficulty,
        num_questions=req.num_questions,
        lesson_id=req.lesson_id,
    )
    return QuizPublicResponse.model_validate(quiz)


@router.get("/topic/{topic_id}", response_model=List[QuizPublicResponse])
def list_topic_quizzes(
    topic_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[QuizPublicResponse]:
    quizzes = QuizService(db).list_quizzes_by_topic(current_user.id, topic_id)
    return [QuizPublicResponse.model_validate(q) for q in quizzes]


@router.get("/{quiz_id}", response_model=QuizPublicResponse)
def get_quiz(
    quiz_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> QuizPublicResponse:
    quiz = QuizService(db).get_quiz(quiz_id, current_user.id)
    return QuizPublicResponse.model_validate(quiz)


@router.post("/{quiz_id}/submit", response_model=QuizAttemptResponse)
async def submit_quiz(
    quiz_id: int,
    req: SubmitQuizRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> QuizAttemptResponse:
    attempt = await QuizService(db).submit_quiz(quiz_id, current_user.id, req.answers)
    return QuizAttemptResponse.model_validate(attempt)


@router.get("/{quiz_id}/results", response_model=List[QuizAttemptResponse])
def get_quiz_results(
    quiz_id: int,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> List[QuizAttemptResponse]:
    attempts = QuizService(db).get_quiz_results(quiz_id, current_user.id)
    return [QuizAttemptResponse.model_validate(a) for a in attempts]
