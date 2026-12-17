# AI Teacher — Multimodal Intelligent Tutoring System

**Final-Year B.Tech Project**
**Title:** Design and Development of a Multimodal Conversational Intelligent Tutoring System with Interruption-Aware Lesson Continuity and Adaptive Teaching

## Key Capabilities

1. **Interruption-Aware Lesson State Engine (Core Innovation)**:
   - Deterministic 7-state finite state machine (`IDLE`, `TEACHING`, `INTERRUPTED`, `ANSWERING_QUESTION`, `WAITING_TO_RESUME`, `RESUMING`, `COMPLETED`) persisted in SQLite/PostgreSQL via SQLAlchemy + Alembic.
   - Supports multiple consecutive interruptions and follow-up questions at any teaching step without overwriting or restarting the lesson syllabus.
   - Idempotent request keys (`client_request_id`) prevent double step advancement on retries.
   - Survives backend/client restarts cleanly.
2. **AI Teaching Engine (Demo Mode + Configurable LLM Provider)**:
   - Provider-independent `BaseAIProvider` supporting both offline `DemoAIProvider` and any OpenAI-compatible REST endpoint (`AI_PROVIDER=openai_compatible`).
3. **Interactive Digital Whiteboard**:
   - Flutter `CustomPainter` board supporting student freehand pen, eraser, stroke size, colors, shapes (line, rectangle, circle), text annotations, undo/redo, clear, and snapshot saving.
   - Safe validated JSON AI drawing command renderer (`line`, `rect`, `circle`, `arrow`, `text`, `formula`, `node`) with zero arbitrary code execution.
4. **Voice Interaction & Speech Interruption**:
   - Modular STT/TTS architecture (`windows_sapi` local synthesis on Windows + OpenAI-compatible option + graceful text/client fallback).
   - Interrupting AI speech immediately stops audio playback, saves the lesson checkpoint, and captures the student's question.
5. **Study Materials & RAG**:
   - Validated PDF upload, text extraction (`pypdf`), chunking, embeddings (`local_hash` or OpenAI-compatible), FAISS/cosine retrieval, and explicit document/page citations.
6. **Quizzes & Real Learning Analytics**:
   - Adaptive MCQ and short-answer quizzes with hints, explanations, weak-topic detection, and live database-driven dashboard & charts (`fl_chart`).

---

## Project Structure

```text
AiTeacher/
├── backend/                  # FastAPI + SQLAlchemy + Alembic + FAISS/RAG + Pytest
│   ├── app/
│   │   ├── api/routes/       # auth, subjects, lessons, teacher, whiteboard, voice, documents, quizzes, progress
│   │   ├── core/             # config, security (PBKDF2 + JWT), logging, exceptions
│   │   ├── database/         # SQLAlchemy base, session, seed data
│   │   ├── models/           # 15 ORM tables
│   │   ├── repositories/     # data access layer
│   │   └── services/         # AI providers, LessonStateEngine, RAG, Voice, Quiz, Progress, Whiteboard validator
│   ├── alembic/              # Database migrations
│   ├── tests/                # Pytest unit & API integration tests
│   ├── .env.example
│   └── requirements.txt
├── frontend/                 # Flutter + Riverpod + Material 3 (Windows Desktop, Web, Mobile-ready)
│   ├── lib/
│   │   ├── core/             # API client, constants, Material 3 themes
│   │   ├── data/             # Models & Riverpod providers
│   │   └── features/         # auth, dashboard, subjects, ai_teacher, whiteboard, voice, documents, quizzes, progress, settings
│   └── test/                 # Flutter widget & model tests
├── docs/                     # Architecture, DB ER, State Machine, API spec, Evaluation & Final Report
├── CHECKLIST.md
└── CHANGELOG.md
```

---

## Setup & Run Instructions (Windows)

### 1. Backend Setup (FastAPI + SQLite)

```powershell
cd c:\project\AiTeacher\backend
Copy-Item .env.example .env
uv venv .venv --python 3.12
uv pip install --python .venv\Scripts\python.exe -r requirements.txt
.\.venv\Scripts\alembic.exe upgrade head
.\.venv\Scripts\uvicorn.exe app.main:app --host 127.0.0.1 --port 8000 --reload
```

- OpenAPI / Swagger UI: `http://127.0.0.1:8000/docs`
- Default Demo Mode (`AI_PROVIDER=demo`) works immediately with zero paid API keys.
- To connect a live LLM (Cloud free tiers or local Ollama), edit `backend/.env` (see [backend/.env.example](backend/.env.example) for Gemini AI Studio, Groq, OpenRouter, and Ollama presets):
  ```env
  AI_PROVIDER=openai_compatible
  AI_API_KEY=your_key_here
  AI_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai
  AI_MODEL=gemini-2.5-flash
  ```

### 2. Frontend Setup (Flutter Web & Desktop)

```powershell
cd c:\project\AiTeacher\frontend
flutter pub get
flutter run -d chrome
```

Or run on Edge / Windows Desktop:
```powershell
flutter run -d edge
flutter run -d windows
```

For production web build and Docker/Nginx/PostgreSQL hosting, see [docs/WEB_DEPLOYMENT.md](docs/WEB_DEPLOYMENT.md).

### 3. Running Automated Tests

**Backend tests:**
```powershell
cd c:\project\AiTeacher\backend
.\.venv\Scripts\python.exe -m pytest -v
```

**Flutter analysis & tests:**
```powershell
cd c:\project\AiTeacher\frontend
flutter analyze
flutter test
```
