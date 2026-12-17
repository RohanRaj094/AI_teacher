"""FastAPI application entry point."""

from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.api.routes import (
    auth,
    documents,
    health,
    lessons,
    progress,
    quizzes,
    subjects,
    teacher,
    voice,
    whiteboard,
)
from app.core.config import get_settings
from app.core.exceptions import AppError
from app.core.logging import logger
from app.database.base import Base
from app.database.seed import seed_initial_data
from app.database.session import SessionLocal, engine
import app.models  # noqa: F401


@asynccontextmanager
async def lifespan(_app: FastAPI):
    settings = get_settings()
    settings.ensure_data_dirs()
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        seed_initial_data(db)
    finally:
        db.close()
    logger.info("AI Teacher backend initialized (AI_PROVIDER=%s)", settings.AI_PROVIDER)
    yield


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(
        title=settings.APP_NAME,
        version=settings.APP_VERSION,
        description="Multimodal Conversational Intelligent Tutoring System with Interruption-Aware Lesson Continuity",
        lifespan=lifespan,
    )

    cors_origins = settings.cors_origin_list()
    allow_wildcard = cors_origins == ["*"]
    if settings.is_production():
        if "change" in settings.SECRET_KEY.lower() or "dev-only" in settings.SECRET_KEY.lower():
            logger.warning("Production environment detected with default SECRET_KEY; override SECRET_KEY via env.")
        if allow_wildcard:
            logger.warning("Production environment detected with CORS_ORIGINS='*'; restrict to frontend origin.")

    app.add_middleware(
        CORSMiddleware,
        allow_origins=cors_origins,
        allow_credentials=not allow_wildcard,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @app.exception_handler(AppError)
    async def app_error_handler(_request: Request, exc: AppError) -> JSONResponse:
        return JSONResponse(
            status_code=exc.status_code,
            content={
                "error": exc.error_code,
                "message": exc.message,
                "details": exc.details,
            },
        )

    api_prefix = "/api/v1"
    app.include_router(health.router, prefix=api_prefix)
    app.include_router(auth.router, prefix=api_prefix)
    app.include_router(subjects.router, prefix=api_prefix)
    app.include_router(lessons.router, prefix=api_prefix)
    app.include_router(teacher.router, prefix=api_prefix)
    app.include_router(whiteboard.router, prefix=api_prefix)
    app.include_router(voice.router, prefix=api_prefix)
    app.include_router(documents.router, prefix=api_prefix)
    app.include_router(quizzes.router, prefix=api_prefix)
    app.include_router(progress.router, prefix=api_prefix)

    return app


app = create_app()
