# System Architecture — AI Teacher (Multimodal Intelligent Tutoring System)

## 1. High-Level Overview

AI Teacher uses a clean **client–server modular architecture** separating presentation (Flutter + Riverpod) from domain logic, persistence, AI orchestration, RAG, voice, and assessment (FastAPI + SQLAlchemy + SQLite/PostgreSQL-ready).

```mermaid
flowchart LR
    subgraph Client ["Flutter Web-First Frontend (Desktop / Tablet / Mobile Browsers & Android)"]
        UI[Material 3 SaaS Shell & Responsive Classroom]
        RT[go_router URL Routing + Refresh Persistence]
        RP[Riverpod State Providers & SSE Stream Consumer]
        WB[CustomPainter Mouse/Touch/Stylus Whiteboard]
        VC[Web Audio / SpeechSynthesis / Windows SAPI Fallback]
        API[REST + SSE + Reconnecting WebSocket Client]
        UI --> RT
        RT --> RP
        RP --> WB
        RP --> VC
        RP --> API
    end

    subgraph Backend ["FastAPI Backend"]
        GW[API Routes & Auth Middleware]
        LSE[Interruption-Aware Lesson State Engine]
        AIT[AI Teaching & Prompt Service]
        AIP[Provider-Independent LLM Layer]
        RAG[PDF & Vector Retrieval Service]
        WBS[Whiteboard Command Validator]
        VCS[Voice STT/TTS Service]
        QAS[Quiz & Assessment Service]
        PGS[Progress & Weak-Topic Analytics]

        GW --> LSE
        GW --> AIT
        GW --> RAG
        GW --> WBS
        GW --> VCS
        GW --> QAS
        GW --> PGS
        LSE --> AIT
        AIT --> AIP
        AIT --> RAG
        AIT --> WBS
    end

    subgraph Storage ["Persistence & Vector Storage"]
        DB[(SQLite / PostgreSQL via SQLAlchemy + Alembic)]
        VS[(FAISS / Local Vector Index + PDF Files)]
    end

    API <-->|HTTPS / WS| GW
    LSE --> DB
    RAG --> VS
    RAG --> DB
    QAS --> DB
    PGS --> DB
    WBS --> DB
```

## 2. Core Architectural Principles

1. **Interruption-Aware State Persistence (Non-LLM State Ownership)**:
   - Lesson continuity never relies solely on LLM chat memory.
   - The `LessonStateEngine` persists exact curriculum structure, subtopic index, teaching step index, completed steps, pending steps, interruption stack, and idempotency keys in relational tables (`lesson_states`, `lesson_state_snapshots`, `interruption_records`).
2. **Provider-Independent AI Layer**:
   - `BaseAIProvider` defines a strict contract (`generate_teaching_step`, `answer_interruption`, `generate_resume_bridge`, `generate_quiz`, `evaluate_short_answer`).
   - `OpenAICompatibleProvider` supports OpenAI, Groq, OpenRouter, Ollama, or Azure-compatible REST endpoints configured via `.env`.
   - `DemoAIProvider` delivers deterministic, rich, pedagogically structured lessons and whiteboard diagrams offline without requiring paid API credentials.
3. **Safe Structured Whiteboard Protocol**:
   - AI-generated visuals must pass `WhiteboardCommandValidator` (Pydantic schema + coordinate normalization `[0.0, 1.0]` + strict command type allowlist: `line`, `rect`, `circle`, `arrow`, `text`, `formula`, `node`).
   - No arbitrary code or script execution is ever permitted.
4. **PostgreSQL Migration Readiness**:
   - All models use SQLAlchemy 2.0 typed declarative mappings, explicit foreign keys, indexed lookup columns, and standard SQL types (JSON columns compatible with SQLite JSON1 and PostgreSQL JSONB/JSON).
5. **Graceful Degradation**:
   - Voice hardware/API unavailability automatically degrades to text mode.
   - External LLM unavailability can transparently report structured errors or run in explicit Demo Mode.
