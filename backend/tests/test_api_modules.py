"""API tests for Auth, Whiteboard, Voice, PDF/RAG, Quizzes, and Progress Dashboard."""

from fastapi.testclient import TestClient


def _build_minimal_pdf(text: str) -> bytes:
    """Create a valid minimal single-page PDF containing extractable text."""
    escaped = text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
    stream_data = f"BT /F1 12 Tf 72 720 Td ({escaped}) Tj ET".encode("latin-1")
    objects = [
        b"1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n",
        b"2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n",
        b"3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj\n",
        f"4 0 obj << /Length {len(stream_data)} >> stream\n".encode("latin-1")
        + stream_data
        + b"\nendstream endobj\n",
        b"5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n",
    ]
    out = bytearray(b"%PDF-1.4\n")
    offsets = [0]
    for obj in objects:
        offsets.append(len(out))
        out.extend(obj)
    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode("latin-1"))
    for off in offsets[1:]:
        out.extend(f"{off:010d} 00000 n \n".encode("latin-1"))
    out.extend(
        f"trailer << /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n".encode("latin-1")
    )
    return bytes(out)


def test_health_and_auth_flow(client: TestClient) -> None:
    health = client.get("/api/v1/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"
    assert health.json()["demo_mode"] is True

    reg = client.post(
        "/api/v1/auth/register",
        json={
            "email": "priya@example.edu",
            "full_name": "Priya Nair",
            "password": "StrongPassword123",
            "preferred_level": "Intermediate",
        },
    )
    assert reg.status_code == 201
    token = reg.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    me = client.get("/api/v1/auth/me", headers=headers)
    assert me.status_code == 200
    assert me.json()["email"] == "priya@example.edu"

    upd = client.patch("/api/v1/auth/me", json={"preferred_level": "Advanced"}, headers=headers)
    assert upd.status_code == 200
    assert upd.json()["preferred_level"] == "Advanced"


def test_whiteboard_save_and_validation(client: TestClient, auth_headers: dict[str, str]) -> None:
    subjects = client.get("/api/v1/subjects").json()
    topic_id = client.get(f"/api/v1/subjects/{subjects[0]['id']}/topics").json()[0]["id"]
    lesson_id = client.post(
        "/api/v1/lessons",
        json={"topic_id": topic_id, "learning_level": "Beginner"},
        headers=auth_headers,
    ).json()["id"]

    save_resp = client.post(
        f"/api/v1/whiteboard/lessons/{lesson_id}",
        json={
            "step_index": 0,
            "title": "Free Body Sketch",
            "student_strokes": [
                {
                    "tool": "pen",
                    "color": "#1E40AF",
                    "stroke_width": 3.0,
                    "points": [{"x": 0.1, "y": 0.2}, {"x": 0.4, "y": 0.5}],
                }
            ],
            "ai_commands": [
                {
                    "type": "line",
                    "start": {"x": 0.1, "y": 0.2},
                    "end": {"x": 0.8, "y": 0.2},
                    "color": "#1E293B",
                }
            ],
        },
        headers=auth_headers,
    )
    assert save_resp.status_code == 201

    latest = client.get(f"/api/v1/whiteboard/lessons/{lesson_id}", headers=auth_headers)
    assert latest.status_code == 200
    assert len(latest.json()["student_strokes_json"]) == 1
    assert latest.json()["ai_commands_json"][0]["type"] == "line"


def test_rag_pdf_upload_search_and_cleanup(client: TestClient, auth_headers: dict[str, str]) -> None:
    # Reject non-PDF
    bad = client.post(
        "/api/v1/documents/upload",
        files={"file": ("notes.txt", b"not a pdf", "text/plain")},
        headers=auth_headers,
    )
    assert bad.status_code == 422

    pdf_bytes = _build_minimal_pdf(
        "Newton second law states net force equals mass times acceleration F equals m a in inertial frames."
    )
    up = client.post(
        "/api/v1/documents/upload",
        files={"file": ("mechanics_notes.pdf", pdf_bytes, "application/pdf")},
        headers=auth_headers,
    )
    assert up.status_code == 201
    doc_id = up.json()["id"]
    assert up.json()["chunk_count"] >= 1

    search = client.post(
        "/api/v1/documents/search",
        json={"query": "mass times acceleration inertial frames", "top_k": 3},
        headers=auth_headers,
    )
    assert search.status_code == 200
    assert search.json()["sufficient_context"] is True
    assert search.json()["results"][0]["document_name"] == "mechanics_notes.pdf"

    del_resp = client.delete(f"/api/v1/documents/{doc_id}", headers=auth_headers)
    assert del_resp.status_code == 204


def test_quiz_scoring_weak_topics_and_real_dashboard(client: TestClient, auth_headers: dict[str, str]) -> None:
    # Fresh student dashboard should have 0 lessons and 0 quiz attempts (no hardcoded fakes)
    dash0 = client.get("/api/v1/progress/dashboard", headers=auth_headers).json()
    assert dash0["lessons_started"] == 0
    assert dash0["total_quiz_attempts"] == 0

    subjects = client.get("/api/v1/subjects").json()
    physics = next(s for s in subjects if s["slug"] == "physics")
    laws = next(t for t in client.get(f"/api/v1/subjects/{physics['id']}/topics").json() if t["slug"] == "laws-of-motion")

    quiz_resp = client.post(
        "/api/v1/quizzes/generate",
        json={"topic_id": laws["id"], "difficulty": "Beginner", "num_questions": 4},
        headers=auth_headers,
    )
    assert quiz_resp.status_code == 201
    quiz = quiz_resp.json()
    assert len(quiz["questions"]) == 4

    # Deliberately submit wrong answers to verify weak-topic flagging
    wrong_answers = {str(q["id"]): "wrong answer" for q in quiz["questions"]}
    sub_resp = client.post(
        f"/api/v1/quizzes/{quiz['id']}/submit",
        json={"answers": wrong_answers},
        headers=auth_headers,
    )
    assert sub_resp.status_code == 200
    assert sub_resp.json()["accuracy_pct"] == 0.0

    weak = client.get("/api/v1/progress/weak-topics", headers=auth_headers).json()
    assert len(weak) == 1
    assert weak[0]["topic_name"] == "Laws of Motion"
    assert weak[0]["is_weak_topic"] is True

    dash1 = client.get("/api/v1/progress/dashboard", headers=auth_headers).json()
    assert dash1["total_quiz_attempts"] == 1
    assert dash1["average_quiz_accuracy"] == 0.0


def test_voice_capabilities_and_fallback(client: TestClient, auth_headers: dict[str, str]) -> None:
    caps = client.get("/api/v1/voice/capabilities", headers=auth_headers)
    assert caps.status_code == 200
    tts = client.post("/api/v1/voice/tts", json={"text": "Hello student!"}, headers=auth_headers)
    assert tts.status_code == 200
    assert tts.json()["text"] == "Hello student!"
