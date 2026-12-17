"""Health check endpoint."""

from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.database.session import get_db
from app.services.ai.provider_factory import get_ai_provider

router = APIRouter(tags=["Health"])


@router.get("/health")
def health_check(db: Session = Depends(get_db)) -> dict:
    settings = get_settings()
    provider = get_ai_provider()
    db.execute(text("SELECT 1"))
    return {
        "status": "ok",
        "app_name": settings.APP_NAME,
        "version": settings.APP_VERSION,
        "ai_provider": provider.provider_name,
        "demo_mode": provider.is_demo_mode,
        "database": "connected",
    }
