"""Authentication and user profile routes."""

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.exceptions import AuthorizationError, ValidationAppError
from app.core.security import create_access_token, hash_password, verify_password
from app.database.seed import DEMO_USER_EMAIL, seed_initial_data
from app.database.session import get_db
from app.models.user import User
from app.repositories.user_repo import UserRepository
from app.schemas.auth import (
    AuthTokenResponse,
    LoginRequest,
    RegisterRequest,
    UpdateProfileRequest,
    UserResponse,
)

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.post("/register", response_model=AuthTokenResponse, status_code=201)
def register(req: RegisterRequest, db: Session = Depends(get_db)) -> AuthTokenResponse:
    repo = UserRepository(db)
    if repo.get_by_email(req.email) is not None:
        raise ValidationAppError("An account with this email already exists.")

    user = repo.create(
        email=req.email,
        full_name=req.full_name,
        hashed_password=hash_password(req.password),
        preferred_level=req.preferred_level,
    )
    token = create_access_token(str(user.id))
    return AuthTokenResponse(access_token=token, user=UserResponse.model_validate(user))


@router.post("/login", response_model=AuthTokenResponse)
def login(req: LoginRequest, db: Session = Depends(get_db)) -> AuthTokenResponse:
    repo = UserRepository(db)
    user = repo.get_by_email(req.email)
    if user is None or not verify_password(req.password, user.hashed_password):
        raise AuthorizationError("Invalid email or password.")

    token = create_access_token(str(user.id))
    return AuthTokenResponse(access_token=token, user=UserResponse.model_validate(user))


@router.post("/demo-login", response_model=AuthTokenResponse)
def demo_login(db: Session = Depends(get_db)) -> AuthTokenResponse:
    """Instant login for evaluating the seeded demo student without creating credentials."""
    seed_initial_data(db)
    repo = UserRepository(db)
    user = repo.get_by_email(DEMO_USER_EMAIL)
    if user is None:
        raise AuthorizationError("Demo user unavailable.")
    token = create_access_token(str(user.id), extra_claims={"demo": True})
    return AuthTokenResponse(access_token=token, user=UserResponse.model_validate(user))


@router.get("/me", response_model=UserResponse)
def get_me(current_user: User = Depends(get_current_user)) -> UserResponse:
    return UserResponse.model_validate(current_user)


@router.patch("/me", response_model=UserResponse)
def update_me(
    req: UpdateProfileRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UserResponse:
    updated = UserRepository(db).update(
        current_user,
        full_name=req.full_name,
        preferred_level=req.preferred_level,
    )
    return UserResponse.model_validate(updated)
