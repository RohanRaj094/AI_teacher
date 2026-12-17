"""Authentication and user profile schemas."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

LearningLevel = Literal["Beginner", "Intermediate", "Advanced"]


class RegisterRequest(BaseModel):
    email: str = Field(..., min_length=5, max_length=255)
    full_name: str = Field(..., min_length=2, max_length=120)
    password: str = Field(..., min_length=6, max_length=128)
    preferred_level: LearningLevel = "Beginner"


class LoginRequest(BaseModel):
    email: str = Field(..., min_length=5, max_length=255)
    password: str = Field(..., min_length=1, max_length=128)


class UpdateProfileRequest(BaseModel):
    full_name: str | None = Field(default=None, min_length=2, max_length=120)
    preferred_level: LearningLevel | None = None


class UserResponse(BaseModel):
    id: int
    email: str
    full_name: str
    preferred_level: str
    is_active: bool
    created_at: datetime

    model_config = {"from_attributes": True}


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse
