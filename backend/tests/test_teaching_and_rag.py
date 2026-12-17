"""Additional tests for RAG-grounded teaching, simplify/repeat, and full quiz mastery."""

from fastapi.testclient import TestClient

from tests.test_api_modules import _build_minimal_pdf


def test_simplify_repeat_and_rag_grounding_in_interruption(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    subjects = client.get("/api/v1/subjects").json()
    physics = next(s for s in subjects if s["slug"] == "physics")
    laws = next(
        t for t in client.get(f"/api/v1/subjects/{physics['id']}/topics").json() if t["slug"] == "laws-of-motion"
    )

    # Upload topic-linked PDF
    pdf_bytes = _build_minimal_pdf(
        "Galileo inertia principle says objects preserve straight-line velocity unless an external push acts."
    )
    up = client.post(
        "/api/v1/documents/upload",
        files={"file": ("galileo_inertia.pdf", pdf_bytes, "application/pdf")},
        data={"topic_id": str(laws["id"])},
        headers=auth_headers,
    )
    assert up.status_code == 201

    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": laws["id"], "learning_level": "Intermediate"},
        headers=auth_headers,
    ).json()["id"]

    client.post(f"/api/v1/teacher/lessons/{lesson_id}/start", json={}, headers=auth_headers)

    simp = client.post(f"/api/v1/teacher/lessons/{lesson_id}/simplify", json={}, headers=auth_headers)
    assert simp.status_code == 200
    assert simp.json()["structured_payload"]["mode"] == "simplification"

    rep = client.post(f"/api/v1/teacher/lessons/{lesson_id}/repeat", json={}, headers=auth_headers)
    assert rep.status_code == 200
    assert "once more" in rep.json()["structured_payload"]["resume_reminder"].lower()

    intr = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/interrupt",
        json={"question": "Explain Galileo inertia principle straight-line velocity"},
        headers=auth_headers,
    )
    assert intr.status_code == 200
    sources = intr.json()["structured_payload"]["sources"]
    assert len(sources) >= 1
    assert sources[0]["document_name"] == "galileo_inertia.pdf"


def test_stream_endpoint_and_websocket_ping(client: TestClient, auth_headers: dict[str, str]) -> None:
    subjects = client.get("/api/v1/subjects").json()
    physics = next(s for s in subjects if s["slug"] == "physics")
    laws = next(
        t for t in client.get(f"/api/v1/subjects/{physics['id']}/topics").json() if t["slug"] == "laws-of-motion"
    )
    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": laws["id"], "learning_level": "Beginner"},
        headers=auth_headers,
    ).json()["id"]

    stream_resp = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/stream/start",
        json={"client_request_id": "stream-start-1"},
        headers=auth_headers,
    )
    assert stream_resp.status_code == 200
    assert "text/event-stream" in stream_resp.headers["content-type"]
    body = stream_resp.text
    assert '"type": "chunk"' in body
    assert '"type": "done"' in body

    token = auth_headers["Authorization"].split(" ", 1)[1]
    with client.websocket_connect(f"/api/v1/teacher/ws/{lesson_id}?token={token}") as ws:
        hello = ws.receive_json()
        assert hello["event"] == "connected"
        assert hello["lesson_id"] == lesson_id
        ws.send_text("ping")
        pong = ws.receive_json()
        assert pong["event"] == "pong"


def test_interactive_check_answer_feedback(client: TestClient, auth_headers: dict[str, str]) -> None:
    subjects = client.get("/api/v1/subjects").json()
    physics = next(s for s in subjects if s["slug"] == "physics")
    laws = next(
        t for t in client.get(f"/api/v1/subjects/{physics['id']}/topics").json() if t["slug"] == "laws-of-motion"
    )
    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": laws["id"], "learning_level": "Beginner"},
        headers=auth_headers,
    ).json()["id"]

    client.post(f"/api/v1/teacher/lessons/{lesson_id}/start", json={}, headers=auth_headers)
    client.post(f"/api/v1/teacher/lessons/{lesson_id}/next", json={}, headers=auth_headers)

    chk = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/check-answer",
        json={"answer": "The loaded cart has more inertia because it has more mass"},
        headers=auth_headers,
    )
    assert chk.status_code == 200
    data = chk.json()
    assert data["check_result"]["is_correct"] is True
    assert data["fsm_state"] == "TEACHING"
    assert data["state"]["current_step_index"] == 1


def test_diagnostic_wrong_retry_stay_on_step_and_personalized_summary(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    subjects = client.get("/api/v1/subjects").json()
    physics = next(s for s in subjects if s["slug"] == "physics")
    laws = next(
        t for t in client.get(f"/api/v1/subjects/{physics['id']}/topics").json() if t["slug"] == "laws-of-motion"
    )
    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": laws["id"], "learning_level": "Beginner"},
        headers=auth_headers,
    ).json()["id"]

    # 1. Warm-up diagnostic in IDLE keeps state IDLE
    diag = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/diagnostic",
        json={},
        headers=auth_headers,
    )
    assert diag.status_code == 200
    diag_data = diag.json()
    assert diag_data["fsm_state"] == "IDLE"
    assert diag_data["structured_payload"]["mode"] == "diagnostic"
    assert diag_data["structured_payload"]["check_question"]

    # 2. Start lesson passing prior_knowledge
    start = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/start",
        json={"prior_knowledge": "I know pushes and pulls change speed, not sure about inertia."},
        headers=auth_headers,
    )
    assert start.status_code == 200
    assert start.json()["fsm_state"] == "TEACHING"

    # 3. Wrong answer triggers why_wrong, hint, can_retry=True, attempt_number=1
    wrong = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/check-answer",
        json={"answer": "no"},
        headers=auth_headers,
    )
    assert wrong.status_code == 200
    wrong_res = wrong.json()["check_result"]
    assert wrong_res["is_correct"] is False
    assert wrong_res["can_retry"] is True
    assert wrong_res["attempt_number"] == 1
    assert wrong_res["why_wrong"]
    assert wrong_res["hint"]

    # 4. Retry with a better answer succeeds with attempt_number=2
    retry = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/check-answer",
        json={"answer": "It will continue rolling at a constant speed unless an external force stops it."},
        headers=auth_headers,
    )
    assert retry.status_code == 200
    retry_res = retry.json()["check_result"]
    assert retry_res["is_correct"] is True
    assert retry_res["can_retry"] is False
    assert retry_res["attempt_number"] == 2

    # 5. Advance to step 1, interrupt, and resume with stay_on_step=True
    nxt = client.post(f"/api/v1/teacher/lessons/{lesson_id}/next", json={}, headers=auth_headers)
    assert nxt.status_code == 200
    assert nxt.json()["state"]["current_step_index"] == 1

    intr = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/interrupt",
        json={"question": "Why does a passenger jerk forward when a bus brakes?"},
        headers=auth_headers,
    )
    assert intr.status_code == 200
    assert intr.json()["fsm_state"] == "WAITING_TO_RESUME"

    resumed_same = client.post(
        f"/api/v1/teacher/lessons/{lesson_id}/resume",
        json={"stay_on_step": True},
        headers=auth_headers,
    )
    assert resumed_same.status_code == 200
    res_data = resumed_same.json()
    assert res_data["fsm_state"] == "TEACHING"
    assert res_data["state"]["current_step_index"] == 1
    assert "return to the exact point" in res_data["structured_payload"]["resume_reminder"].lower()

    # 6. Complete remaining steps and verify summary references doubts/missed checks
    total_steps = res_data["state"]["total_steps"]
    final_turn = None
    for _ in range(total_steps):
        step_resp = client.post(f"/api/v1/teacher/lessons/{lesson_id}/next", json={}, headers=auth_headers)
        assert step_resp.status_code == 200
        final_turn = step_resp.json()
        if final_turn["fsm_state"] == "COMPLETED":
            break

    assert final_turn is not None
    assert final_turn["fsm_state"] == "COMPLETED"
    summary_payload = final_turn["structured_payload"]
    assert summary_payload["mode"] == "summary"
    assert "resolved 1 doubt(s)" in summary_payload["explanation"].lower()
    assert summary_payload["summary_point"]

