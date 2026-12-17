"""Pytest fixtures providing isolated per-test SQLite databases and TestClient."""

import os
from pathlib import Path
from typing import Generator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import Session, sessionmaker

# Ensure test environment uses demo mode and isolated paths before importing app
os.environ["AI_PROVIDER"] = "demo"
os.environ["EMBEDDING_PROVIDER"] = "local_hash"
os.environ["STT_PROVIDER"] = "client_fallback"
os.environ["TTS_PROVIDER"] = "client_fallback"

from app.database.base import Base  # noqa: E402
from app.database.seed import seed_initial_data  # noqa: E402
from app.database.session import get_db  # noqa: E402
from app.main import create_app  # noqa: E402
import app.models  # noqa: F401, E402


@pytest.fixture()
def db_path(tmp_path: Path) -> Path:
    return tmp_path / "test_aiteacher.db"


@pytest.fixture()
def db_session_factory(db_path: Path, tmp_path: Path):
    os.environ["UPLOAD_DIR"] = str(tmp_path / "uploads")
    os.environ["VECTOR_INDEX_DIR"] = str(tmp_path / "vector_store")
    from app.core.config import get_settings

    get_settings.cache_clear()
    get_settings().ensure_data_dirs()

    url = f"sqlite:///{db_path.as_posix()}"
    engine = create_engine(url, connect_args={"check_same_thread": False})

    @event.listens_for(engine, "connect")
    def _set_fk(dbapi_conn, _rec):
        cur = dbapi_conn.cursor()
        cur.execute("PRAGMA foreign_keys=ON")
        cur.close()

    Base.metadata.create_all(bind=engine)
    TestingSessionLocal = sessionmaker(bind=engine, autocommit=False, autoflush=False, class_=Session)

    db = TestingSessionLocal()
    try:
        seed_initial_data(db)
    finally:
        db.close()

    yield TestingSessionLocal
    engine.dispose()


@pytest.fixture()
def client(db_session_factory) -> Generator[TestClient, None, None]:
    app = create_app()

    def _override_get_db():
        db = db_session_factory()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = _override_get_db
    with TestClient(app) as c:
        yield c


@pytest.fixture()
def auth_headers(client: TestClient) -> dict[str, str]:
    resp = client.post("/api/v1/auth/demo-login")
    assert resp.status_code == 200
    token = resp.json()["access_token"]
    return {"Authorization": f"Bearer {token}"}
