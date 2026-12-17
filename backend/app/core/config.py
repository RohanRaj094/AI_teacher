"""Application configuration loaded from environment variables."""

from functools import lru_cache
from pathlib import Path
from typing import List

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_ROOT = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    """Typed application settings backed by environment variables or .env."""

    model_config = SettingsConfigDict(
        env_file=str(BACKEND_ROOT / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    APP_NAME: str = "AI Teacher - Multimodal Intelligent Tutoring System"
    APP_VERSION: str = "1.0.0"
    ENVIRONMENT: str = "development"
    DEBUG: bool = True

    SECRET_KEY: str = "dev-only-change-before-production-secret-key-32bytes"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440

    DATABASE_URL: str = f"sqlite:///{(BACKEND_ROOT / 'data' / 'aiteacher.db').as_posix()}"
    CORS_ORIGINS: str = "*"

    # AI Provider
    AI_PROVIDER: str = "demo"  # demo | openai_compatible
    AI_API_KEY: str = ""
    AI_BASE_URL: str = "https://api.openai.com/v1"
    AI_MODEL: str = "gpt-4o-mini"
    AI_TIMEOUT_SECONDS: int = 45

    # RAG / Embeddings
    EMBEDDING_PROVIDER: str = "local_hash"  # local_hash | openai_compatible
    EMBEDDING_MODEL: str = "text-embedding-3-small"
    MAX_UPLOAD_SIZE_MB: int = 15
    UPLOAD_DIR: str = str(BACKEND_ROOT / "data" / "uploads")
    VECTOR_INDEX_DIR: str = str(BACKEND_ROOT / "data" / "vector_store")

    # Voice
    STT_PROVIDER: str = "client_fallback"  # client_fallback | openai_compatible
    TTS_PROVIDER: str = "windows_sapi"  # windows_sapi | client_fallback | openai_compatible
    VOICE_API_KEY: str = ""
    VOICE_BASE_URL: str = "https://api.openai.com/v1"

    @field_validator("DATABASE_URL")
    @classmethod
    def resolve_relative_sqlite_path(cls, value: str) -> str:
        """Resolve relative sqlite:///./ paths relative to backend root."""
        prefix = "sqlite:///./"
        if value.startswith(prefix):
            rel = value[len(prefix):]
            return f"sqlite:///{(BACKEND_ROOT / rel).as_posix()}"
        return value

    def cors_origin_list(self) -> List[str]:
        if self.CORS_ORIGINS.strip() == "*":
            return ["*"]
        return [o.strip() for o in self.CORS_ORIGINS.split(",") if o.strip()]

    def is_production(self) -> bool:
        return self.ENVIRONMENT.lower() == "production"

    def ensure_data_dirs(self) -> None:
        """Ensure runtime data directories exist."""
        (BACKEND_ROOT / "data").mkdir(parents=True, exist_ok=True)
        Path(self.UPLOAD_DIR).mkdir(parents=True, exist_ok=True)
        Path(self.VECTOR_INDEX_DIR).mkdir(parents=True, exist_ok=True)


@lru_cache
def get_settings() -> Settings:
    settings = Settings()
    settings.ensure_data_dirs()
    return settings
