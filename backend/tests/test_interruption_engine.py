"""Mandatory tests for the Interruption-Aware Lesson State Machine & Continuity Engine."""

from fastapi.testclient import TestClient
from sqlalchemy import select

from app.main import create_app
from app.database.session import get_db
from app.models.subject import Topic


def _get_laws_of_motion_topic_id(client: TestClient) -> int:
    subjects = client.get("/api/v1/subjects").json()
    physics = next(s for s in subjects if s["slug"] == "physics")
    topics = client.get(f"/api/v1/subjects/{physics['id']}/topics").json()
    laws = next(t for t in topics if t["slug"] == "laws-of-motion")
    return laws["id"]


def test_mandatory_interruption_followup_and_resume_workflow(
    client: TestClient, auth_headers: dict[str, str], db_session_factory
) -> None:
    topic_id = _get_laws_of_motion_topic_id(client)

    # 1. Create lesson -> IDLE
    create_resp = client.post(
        "/api/v1/lessons",
        json={"topic_id": topic_id, "learning_level": "Beginner"},
        headers=auth_headers,
    )
    assert create_resp.status_code == 201
    lesson_id = create_resp.json()["id"]
    assert create_resp.json()["state"]["fsm_state"] == "IDLE"
    total_steps = create_resp.json()["state"]["total_steps"]
    assert total_steps == 5

    # 2. Start lesson -> TEACHING Step 0
    start_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/start",
        json={"client_request_id": "req-start-1"},
        headers=auth_headers,
    )
    assert start_resp.status_code == 200
    assert start_resp.json()["fsm_state"] == "TEACHING"
    assert start_resp.json()["state"]["current_step_index"] == 0

    # 3. Advance to Step 1 (Newton's First Law)
    step1_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/next",
        json={"client_request_id": "req-next-1"},
        headers=auth_headers,
    )
    assert step1_resp.status_code == 200
    assert step1_resp.json()["state"]["current_step_index"] == 1
    assert "First Law" in step1_resp.json()["state"]["current_subtopic"]
    assert step1_resp.json()["state"]["completed_steps"] == [0]

    # 4. Student interrupts during Step 1
    int1_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/interrupt",
        json={
            "question": "Can you explain inertia with a real-life example?",
            "client_request_id": "req-int-1",
        },
        headers=auth_headers,
    )
    assert int1_resp.status_code == 200
    int1_data = int1_resp.json()
    assert int1_data["fsm_state"] == "WAITING_TO_RESUME"
    assert int1_data["state"]["current_step_index"] == 1
    assert int1_data["state"]["completed_steps"] == [0]
    assert "inertia" in int1_data["teacher_message"]["content"].lower()

    # 5. Student asks follow-up question
    fu_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/followup",
        json={
            "question": "Why do passengers lean forward when a bus brakes?",
            "client_request_id": "req-fu-1",
        },
        headers=auth_headers,
    )
    assert fu_resp.status_code == 200
    fu_data = fu_resp.json()
    assert fu_data["fsm_state"] == "WAITING_TO_RESUME"
    # Saved lesson state MUST NOT be overwritten or advanced by follow-ups
    assert fu_data["state"]["current_step_index"] == 1
    assert fu_data["state"]["completed_steps"] == [0]

    # 6. Student resumes lesson -> bridge reminder + Step 2 (F = ma)
    resume1_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/resume",
        json={"client_request_id": "req-res-1"},
        headers=auth_headers,
    )
    assert resume1_resp.status_code == 200
    res1_data = resume1_resp.json()
    assert res1_data["fsm_state"] == "TEACHING"
    assert res1_data["state"]["current_step_index"] == 2
    assert res1_data["state"]["completed_steps"] == [0, 1]
    assert res1_data["structured_payload"]["resume_reminder"] != ""
    assert "Second Law" in res1_data["state"]["current_subtopic"]

    # 7. Second consecutive interruption on Step 2
    int2_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/interrupt",
        json={
            "question": "What does net force mean in F = ma?",
            "client_request_id": "req-int-2",
        },
        headers=auth_headers,
    )
    assert int2_resp.status_code == 200
    assert int2_resp.json()["fsm_state"] == "WAITING_TO_RESUME"
    assert int2_resp.json()["state"]["current_step_index"] == 2

    # 8. Resume again -> advances to Step 3 (Newton's Third Law)
    resume2_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/resume",
        json={"client_request_id": "req-res-2"},
        headers=auth_headers,
    )
    assert resume2_resp.status_code == 200
    assert resume2_resp.json()["fsm_state"] == "TEACHING"
    assert resume2_resp.json()["state"]["current_step_index"] == 3
    assert resume2_resp.json()["state"]["completed_steps"] == [0, 1, 2]

    # 9. Simulate application restart (fresh FastAPI app + fresh DB session)
    restarted_app = create_app()

    def _override_db():
        db = db_session_factory()
        try:
            yield db
        finally:
            db.close()

    restarted_app.dependency_overrides[get_db] = _override_db
    with TestClient(restarted_app) as restarted_client:
        detail_resp = restarted_client.get(f"/api/v1/lessons/{lesson_id}", headers=auth_headers)
        assert detail_resp.status_code == 200
        detail = detail_resp.json()
        assert detail["state"]["fsm_state"] == "TEACHING"
        assert detail["state"]["current_step_index"] == 3
        assert detail["state"]["completed_steps"] == [0, 1, 2]
        assert len(detail["interruptions"]) == 2
        assert detail["interruptions"][0]["followup_count"] == 1
        assert detail["interruptions"][0]["status"] == "resolved"
        assert detail["interruptions"][1]["status"] == "resolved"


def test_idempotency_prevents_double_step_advance(client: TestClient, auth_headers: dict[str, str]) -> None:
    topic_id = _get_laws_of_motion_topic_id(client)
    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": topic_id, "learning_level": "Beginner"},
        headers=auth_headers,
    ).json()["id"]

    client.post(f"/api/v1/teacher/lessons/{lesson_id}/start", json={"client_request_id": "s1"}, headers=auth_headers)
    first = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/next",
        json={"client_request_id": "dup-next-key"},
        headers=auth_headers,
    )
    retry = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/next",
        json={"client_request_id": "dup-next-key"},
        headers=auth_headers,
    )

    assert first.status_code == 200
    assert retry.status_code == 200
    assert first.json()["state"]["current_step_index"] == 1
    assert retry.json()["state"]["current_step_index"] == 1
    assert retry.json()["idempotent_replay"] is True


def test_invalid_state_transitions_rejected_with_409(client: TestClient, auth_headers: dict[str, str]) -> None:
    topic_id = _get_laws_of_motion_topic_id(client)
    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": topic_id, "learning_level": "Beginner"},
        headers=auth_headers,
    ).json()["id"]

    # Cannot resume when IDLE
    r1 = client.post(f"/api/v1/teacher/lessons/{lesson_id}/resume", json={}, headers=auth_headers)
    assert r1.status_code == 409

    # Start lesson -> TEACHING
    client.post(f"/api/v1/teacher/lessons/{lesson_id}/start", json={}, headers=auth_headers)

    # Cannot followup when TEACHING (not interrupted)
    r2 = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/followup",
        json={"question": "Follow up without interruption?"},
        headers=auth_headers,
    )
    assert r2.status_code == 409

    # Interrupt -> WAITING_TO_RESUME
    client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/interrupt",
        json={"question": "Wait, what is force?"},
        headers=auth_headers,
    )

    # Cannot advance next step while WAITING_TO_RESUME
    r3 = client.post(f"/api/v1/teacher/lessons/{lesson_id}/next", json={}, headers=auth_headers)
    assert r3.status_code == 409
