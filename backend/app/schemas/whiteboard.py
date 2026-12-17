"""Whiteboard drawing command and snapshot schemas."""

from datetime import datetime
from typing import Any, Dict, List, Literal, Optional

from pydantic import BaseModel, Field


class NormalizedPoint(BaseModel):
    x: float = Field(..., ge=0.0, le=1.0)
    y: float = Field(..., ge=0.0, le=1.0)


class AIWhiteboardCommand(BaseModel):
    type: Literal["line", "rect", "circle", "arrow", "text", "formula", "node"]
    start: Optional[NormalizedPoint] = None
    end: Optional[NormalizedPoint] = None
    center: Optional[NormalizedPoint] = None
    position: Optional[NormalizedPoint] = None
    radius: Optional[float] = Field(default=None, gt=0.0, le=0.5)
    width: Optional[float] = Field(default=None, gt=0.0, le=1.0)
    height: Optional[float] = Field(default=None, gt=0.0, le=1.0)
    text: Optional[str] = Field(default=None, max_length=240)
    color: str = Field(default="#1E293B", max_length=24)
    stroke_width: float = Field(default=2.0, ge=0.5, le=12.0)
    fill_color: Optional[str] = Field(default=None, max_length=24)


class StudentStroke(BaseModel):
    tool: Literal["pen", "eraser", "line", "rect", "circle", "text"] = "pen"
    color: str = "#1E40AF"
    stroke_width: float = Field(default=3.0, ge=1.0, le=24.0)
    points: List[NormalizedPoint] = []
    text: Optional[str] = Field(default=None, max_length=240)


class SaveWhiteboardRequest(BaseModel):
    step_index: int = Field(default=0, ge=0)
    title: str = Field(default="Lesson Whiteboard", max_length=200)
    student_strokes: List[Dict[str, Any]] = []
    ai_commands: List[AIWhiteboardCommand] = []


class WhiteboardSnapshotResponse(BaseModel):
    id: int
    lesson_id: int
    step_index: int
    title: str
    student_strokes_json: List[Dict[str, Any]]
    ai_commands_json: List[Dict[str, Any]]
    created_at: datetime
    updated_at: datetime

    model_config = {"from_attributes": True}
