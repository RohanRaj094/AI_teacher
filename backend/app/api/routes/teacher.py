"""AI Teacher interaction, streaming, and Interruption-Aware State Machine routes."""

import asyncio
import json
from collections import defaultdict
from typing import Dict, List, Literal, Optional

from fastapi import APIRouter, Depends, Query, WebSocket, WebSocketDisconnect
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.exceptions import AuthorizationError, ValidationAppError
from app.core.security import decode_access_token
from app.database.session import get_db
from app.models.lesson import Lesson
from app.models.user import User
from app.schemas.teacher import (
    CheckAnswerRequest,
    FollowupQuestionRequest,
    InterruptQuestionRequest,
    TeacherActionRequest,
)
from app.services.lesson.lesson_state_engine import ALLOWED_ACTIONS_BY_STATE, LessonStateEngine

router = APIRouter(prefix="/teacher", tags=["AI Teacher & Interruption Engine"])


class StreamTurnRequest(BaseModel):
    question: Optional[str] = Field(default=None, max_length=2000)
    prior_knowledge: Optional[str] = Field(default=None, max_length=1000)
    stay_on_step: bool = False
    client_request_id: Optional[str] = Field(default=None, max_length=128)


class LessonWSManager:
    """Broadcasts live lesson state and streaming events over WebSocket per lesson ID."""

    def __init__(self) -> None:
        self.connections: Dict[int, List[WebSocket]] = defaultdict(list)

    async def connect(self, lesson_id: int, websocket: WebSocket) -> None:
        await websocket.accept()
        self.connections[lesson_id].append(websocket)

    def disconnect(self, lesson_id: int, websocket: WebSocket) -> None:
        if websocket in self.connections.get(lesson_id, []):
            self.connections[lesson_id].remove(websocket)

    async def broadcast(self, lesson_id: int, event: dict) -> None:
        dead: List[WebSocket] = []
        for ws in self.connections.get(lesson_id, []):
            try:
                await ws.send_json(event)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(lesson_id, ws)


ws_manager = LessonWSManager()


async def _execute_action(
    db: Session,
    lesson_id: int,
    user_id: int,
    action: str,
    question: Optional[str] = None,
    prior_knowledge: Optional[str] = None,
    stay_on_step: bool = False,
    client_request_id: Optional[str] = None,
) -> dict:
    engine = LessonStateEngine(db)
    if action == "diagnostic":
        return await engine.ask_diagnostic(lesson_id, user_id, client_request_id)
    if action == "start":
        return await engine.start_lesson(lesson_id, user_id, client_request_id, prior_knowledge=prior_knowledge)
    if action == "next":
        return await engine.next_step(lesson_id, user_id, client_request_id)
    if action == "resume":
        return await engine.resume_lesson(lesson_id, user_id, client_request_id, stay_on_step=stay_on_step)
    if action == "simplify":
        return await engine.simplify_current_step(lesson_id, user_id, client_request_id)
    if action == "repeat":
        return await engine.repeat_current_step(lesson_id, user_id, client_request_id)
    if action == "interrupt":
        if not question or not question.strip():
            raise ValidationAppError("Question is required to interrupt a lesson.")
        return await engine.interrupt_lesson(lesson_id, user_id, question, client_request_id)
    if action == "followup":
        if not question or not question.strip():
            raise ValidationAppError("Question is required for a follow-up.")
        return await engine.answer_followup(lesson_id, user_id, question, client_request_id)
    raise ValidationAppError(f"Unsupported teacher action '{action}'.")


@router.post("/lessons/{lesson_id}/diagnostic")
async def diagnostic_check(
    lesson_id: int,
    req: TeacherActionRequest = TeacherActionRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).ask_diagnostic(
        lesson_id=lesson_id,
        user_id=current_user.id,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/start")
async def start_teaching(
    lesson_id: int,
    req: TeacherActionRequest = TeacherActionRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).start_lesson(
        lesson_id=lesson_id,
        user_id=current_user.id,
        client_request_id=req.client_request_id,
        prior_knowledge=req.prior_knowledge,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/next")
async def next_teaching_step(
    lesson_id: int,
    req: TeacherActionRequest = TeacherActionRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).next_step(
        lesson_id=lesson_id,
        user_id=current_user.id,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/interrupt")
async def interrupt_lesson(
    lesson_id: int,
    req: InterruptQuestionRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).interrupt_lesson(
        lesson_id=lesson_id,
        user_id=current_user.id,
        question=req.question,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/followup")
async def followup_question(
    lesson_id: int,
    req: FollowupQuestionRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).answer_followup(
        lesson_id=lesson_id,
        user_id=current_user.id,
        question=req.question,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/resume")
async def resume_lesson(
    lesson_id: int,
    req: TeacherActionRequest = TeacherActionRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).resume_lesson(
        lesson_id=lesson_id,
        user_id=current_user.id,
        client_request_id=req.client_request_id,
        stay_on_step=req.stay_on_step,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/simplify")
async def simplify_explanation(
    lesson_id: int,
    req: TeacherActionRequest = TeacherActionRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).simplify_current_step(
        lesson_id=lesson_id,
        user_id=current_user.id,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/repeat")
async def repeat_explanation(
    lesson_id: int,
    req: TeacherActionRequest = TeacherActionRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).repeat_current_step(
        lesson_id=lesson_id,
        user_id=current_user.id,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/check-answer")
async def check_step_answer(
    lesson_id: int,
    req: CheckAnswerRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict:
    result = await LessonStateEngine(db).evaluate_check_answer(
        lesson_id=lesson_id,
        user_id=current_user.id,
        student_answer=req.answer,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})
    return result


@router.post("/lessons/{lesson_id}/stream/{action}")
async def stream_teacher_action(
    lesson_id: int,
    action: Literal["diagnostic", "start", "next", "interrupt", "followup", "resume", "simplify", "repeat"],
    req: StreamTurnRequest = StreamTurnRequest(),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> StreamingResponse:
    """Execute a validated state-machine action and stream teacher content progressively via SSE."""
    result = await _execute_action(
        db=db,
        lesson_id=lesson_id,
        user_id=current_user.id,
        action=action,
        question=req.question,
        prior_knowledge=req.prior_knowledge,
        stay_on_step=req.stay_on_step,
        client_request_id=req.client_request_id,
    )
    await ws_manager.broadcast(lesson_id, {"event": "state_update", "data": result})

    full_text = str(result.get("teacher_message", {}).get("content", ""))

    async def event_stream():
        words = full_text.split(" ")
        chunk_size = 5
        for i in range(0, len(words), chunk_size):
            piece = " ".join(words[i : i + chunk_size])
            if i + chunk_size < len(words):
                piece += " "
            yield f"data: {json.dumps({'type': 'chunk', 'delta': piece})}\n\n"
            await asyncio.sleep(0.015)
        yield f"data: {json.dumps({'type': 'done', 'result': result})}\n\n"

    return StreamingResponse(
        event_stream(),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )


@router.websocket("/ws/{lesson_id}")
async def lesson_websocket(
    websocket: WebSocket,
    lesson_id: int,
    token: Optional[str] = Query(default=None),
    db: Session = Depends(get_db),
) -> None:
    initial_state: Optional[dict] = None
    if token:
        try:
            claims = decode_access_token(token)
            user_id = int(claims.get("sub", "0"))
            lesson = db.get(Lesson, lesson_id)
            if lesson is None or lesson.user_id != user_id:
                await websocket.close(code=1008)
                return
            if lesson.state is not None:
                initial_state = {
                    "fsm_state": lesson.state.fsm_state,
                    "current_step_index": lesson.state.current_step_index,
                    "current_subtopic": lesson.state.current_subtopic,
                    "allowed_actions": ALLOWED_ACTIONS_BY_STATE.get(lesson.state.fsm_state, []),
                }
        except (AuthorizationError, ValueError):
            await websocket.close(code=1008)
            return

    await ws_manager.connect(lesson_id, websocket)
    try:
        await websocket.send_json(
            {"event": "connected", "lesson_id": lesson_id, "state": initial_state}
        )
        while True:
            raw = await websocket.receive_text()
            if raw.strip().lower() == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        ws_manager.disconnect(lesson_id, websocket)
