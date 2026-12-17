# Presentation Slides Outline — AI Teacher (Final-Year B.Tech Viva)

## Slide 1 — Title Slide
- **Title**: Design and Development of a Multimodal Conversational Intelligent Tutoring System with Interruption-Aware Lesson Continuity and Adaptive Teaching
- **Stack**: Flutter (Dart, Material 3, Riverpod) + FastAPI (Python, SQLAlchemy, Alembic, FAISS)

## Slide 2 — Problem Statement
- Real students interrupt lessons constantly to clarify terms and examples.
- Generic AI chatbots store everything in a flat chat buffer -> lose syllabus position, repeat concepts, or restart lessons.
- Need: Human-like tutoring continuity across interruptions, voice, whiteboard visuals, and study notes.

## Slide 3 — Literature Review & Research Gap
- Classical conversational ITS: Graesser et al. (*AutoTutor*, 2001, 2005, 2016).
- LLM tutoring adaptivity gaps: Cohn et al.; Borchers & Shou (2025).
- **Gap**: Decoupling lesson-state ownership from LLM memory to guarantee exact resumption after multi-turn interruptions.

## Slide 4 — Core Innovation: Interruption-Aware State Machine
- 7 deterministic states: `IDLE`, `TEACHING`, `INTERRUPTED`, `ANSWERING_QUESTION`, `WAITING_TO_RESUME`, `RESUMING`, `COMPLETED`.
- Immutable DB checkpoints (`lesson_state_snapshots`) + `client_request_id` idempotency + strict 409 invalid-transition rejection.

## Slide 5 — System Architecture
- Client-server modular architecture (Flutter Desktop/Web/Mobile ↔ FastAPI REST/WebSocket ↔ SQLite/PostgreSQL + FAISS).
- Provider-independent AI layer (`DemoAIProvider` + `OpenAICompatibleProvider`).

## Slide 6 — Database ER Design
- 15 normalized tables covering Users, Subjects, Topics, Lessons, LessonStates, Snapshots, Messages, Interruptions, Documents, Chunks, Quizzes, Questions, Attempts, Progress, and Whiteboards.

## Slide 7 — AI Teacher & Interactive Whiteboard
- Desktop 3-panel layout: Syllabus Stepper | Structured Conversation | `CustomPainter` Whiteboard.
- Safe validated JSON drawing commands (`line`, `rect`, `circle`, `arrow`, `node`, `formula`, `text`) — zero arbitrary code execution.

## Slide 8 — Multimodal Voice & Study Material RAG
- Voice interruption: tapping Mic immediately cancels active TTS, checkpoints state, and captures the student's question (with text fallback).
- PDF RAG pipeline: Validate → Extract (`pypdf`) → Chunk → Embed → FAISS search → Cite exact filename & page.

## Slide 9 — Quizzes & Real-Time Progress Analytics
- Mixed MCQ + short-answer generation with hints, instant grading, weak-topic detection (`< 70%`), and live `fl_chart` visualizations.

## Slide 10 — Verification & Automated Testing
- Automated backend `pytest` suite covering the mandatory multi-interruption workflow, restart recovery, idempotency, RAG, whiteboard, and quiz scoring.
- Flutter `flutter analyze` and widget tests.

## Slide 11 — Evaluation Methodology (Conditions A / B / C)
- Planned comparison of Baseline Chatbot (A) vs Continuity Text Tutor (B) vs Full Multimodal Tutor (C) across learning gain, resumption success, latency, and usability.

## Slide 12 — Conclusion & Future Work
- Reliable, extensible, and academically defensible ITS platform ready for PostgreSQL scaling and live classroom evaluation.
