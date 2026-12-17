# Final-Year B.Tech Project Report

## Design and Development of a Multimodal Conversational Intelligent Tutoring System with Interruption-Aware Lesson Continuity and Adaptive Teaching

---

## Abstract

Conventional Large Language Model (LLM) chatbots deliver explanations as flat conversational streams. When a student interrupts an active lesson to ask clarifying or tangential questions, stateless chat interfaces frequently lose track of the original syllabus, repeat completed material, or restart explanations prematurely. This project presents **AI Teacher**, a multimodal Intelligent Tutoring System (ITS) built with a **Flutter** cross-platform frontend and a **FastAPI** Python backend. Its central engineering and research contribution is a deterministic **Interruption-Aware Lesson State Engine** backed by a 7-state finite state machine (`IDLE`, `TEACHING`, `INTERRUPTED`, `ANSWERING_QUESTION`, `WAITING_TO_RESUME`, `RESUMING`, `COMPLETED`) and relational persistence (SQLite/PostgreSQL via SQLAlchemy and Alembic). Surrounding this core engine are a provider-independent AI abstraction (supporting offline Demo Mode and OpenAI-compatible LLMs), a safe JSON-validated `CustomPainter` digital whiteboard, modular voice interaction with interruption cancellation, Retrieval-Augmented Generation (RAG) over student-uploaded PDFs, adaptive quizzes, and database-driven weak-topic analytics.

---

## 1. Problem Statement & Motivation

Human tutors naturally manage mid-lesson questions: when a student raises a hand to ask *"Can you give a real-life example of inertia?"*, the teacher pauses Newton's First Law, answers the question and any follow-ups, reminds the class where they paused, and continues seamlessly to Newton's Second Law. By contrast, generic conversational AI assistants merge syllabus delivery and side questions into one undifferentiated prompt history, causing topic drift and lost lesson continuity.

## 2. Objectives

1. Deliver structured, topic-by-topic explanations adapted to Beginner, Intermediate, and Advanced levels.
2. Support mid-lesson interruptions and multi-turn follow-up questions without mutating or losing the saved teaching cursor.
3. Resume interrupted lessons with an explicit context-bridge reminder at the exact next planned step.
4. Provide an interactive digital whiteboard combining student drawing tools with safe, JSON-validated AI diagrams.
5. Integrate replaceable Speech-to-Text / Text-to-Speech voice interaction with immediate speech interruption and text fallback.
6. Ground answers in student-uploaded PDF study materials via chunking, embeddings, and vector retrieval with transparent source citations.
7. Evaluate mastery through mixed MCQ/short-answer quizzes and compute real-time progress and weak-topic analytics.

## 3. Literature Review & Research Gap

Conversational Intelligent Tutoring Systems have a rich history establishing the pedagogical value of natural-language mixed-initiative dialogue:

- **Graesser et al. (2001)** introduced conversational dialogue mechanisms in ITS (*"Intelligent Tutoring Systems with Conversational Dialogue"*, *AI Magazine*, 22(4), DOI: `10.1609/aimag.v22i4.1591`), demonstrating how expectation- and misconception-tailored dialogue scaffolds conceptual learning.
- **Graesser et al. (2005)** formalized **AutoTutor** (*"AutoTutor: An Intelligent Tutoring System With Mixed-Initiative Dialogue"*, *IEEE Transactions on Education*, DOI: `10.1109/TE.2005.856149`), allowing students to ask questions while the tutor guides problem-solving.
- **Graesser (2016)** synthesized empirical evidence across domains (*"Conversations with AutoTutor Help Students Learn"*, *International Journal of Artificial Intelligence in Education*, DOI: `10.1007/s40593-015-0086-4`).
- Modern LLM-based tutoring studies such as **Cohn et al.** (*"A Theory of Adaptive Scaffolding for LLM-Based Pedagogical Agents"*) and **Borchers & Shou (2025)** (*"Can Large Language Models Match Tutoring System Adaptivity? A Benchmarking Study"*) highlight that raw LLMs struggle to maintain deterministic learner-model state and adaptive scaffolding compared to structured ITS architectures.

**Research Gap**: While LLM tutors excel at natural-language generation, relying solely on LLM token context windows for lesson state leaves lesson progression vulnerable to student interruptions, retries, and session restarts. Investigating explicit **database-backed FSM lesson-state management** decoupled from LLM prompt history addresses this reliability gap.

## 4. Proposed Methodology & System Architecture

Refer to [ARCHITECTURE.md](ARCHITECTURE.md), [DATABASE_DESIGN.md](DATABASE_DESIGN.md), and [LESSON_STATE_MACHINE.md](LESSON_STATE_MACHINE.md).

### 4.1 UML Component & Sequence Diagram (Interruption & Resumption)

```mermaid
sequenceDiagram
    actor Student
    participant UI as Flutter AI Teacher UI
    participant API as FastAPI Teacher Route
    participant Engine as LessonStateEngine
    participant DB as SQLite / PostgreSQL
    participant AI as AI Provider (Demo / LLM)

    Student->>UI: Click "Next Teaching Step"
    UI->>API: POST /teacher/lessons/{id}/next (client_request_id)
    API->>Engine: next_step()
    Engine->>DB: Update step=1 (Newton's 1st Law), save snapshot
    Engine->>AI: generate_teaching_step()
    AI-->>Engine: Structured explanation + whiteboard JSON
    Engine-->>UI: State=TEACHING, Step 2/5

    Student->>UI: Interrupt: "Explain inertia with real-life example?"
    UI->>API: POST /teacher/lessons/{id}/interrupt
    API->>Engine: interrupt_lesson()
    Engine->>DB: Transition TEACHING -> INTERRUPTED -> snapshot saved
    Engine->>AI: answer_interruption() (step_index preserved at 1)
    Engine->>DB: Record InterruptionRecord, transition -> WAITING_TO_RESUME
    Engine-->>UI: State=WAITING_TO_RESUME + Answer

    Student->>UI: Follow-up: "Why do passengers lean forward?"
    UI->>API: POST /teacher/lessons/{id}/followup
    Engine->>DB: Increment followup_count (cursor UNCHANGED at 1)
    Engine-->>UI: State=WAITING_TO_RESUME + Follow-up Answer

    Student->>UI: Click "Continue Lesson"
    UI->>API: POST /teacher/lessons/{id}/resume
    Engine->>DB: Resolve interruption, advance step=2 (Newton's 2nd Law)
    Engine->>AI: generate_resume_bridge()
    Engine->>DB: Transition RESUMING -> TEACHING, save snapshot
    Engine-->>UI: Bridge reminder + Step 3/5 (F = ma)
```

## 5. Implementation Summary

- **Backend**: Python 3.12, FastAPI, SQLAlchemy 2.1, Alembic migrations (`15` relational tables), PBKDF2-HMAC-SHA256 + JWT authentication, Pydantic v2 validation, FAISS/NumPy vector retrieval over `pypdf`-extracted PDF chunks, Windows SAPI / OpenAI-compatible voice facade, and WebSocket live state broadcast.
- **Frontend**: Flutter 3.44 / Dart 3.12, Riverpod 3 state management, Material 3 Light/Dark responsive layout (3-panel desktop workspace and tabbed mobile workspace), `CustomPainter` whiteboard, `fl_chart` progress analytics, and `file_picker` PDF upload.

## 6. Testing & Verification

Detailed automated test execution results are documented in [TESTING_REPORT.md](TESTING_REPORT.md).

## 7. Evaluation Plan

The structured comparative evaluation procedure across Conditions A, B, and C is defined in [EVALUATION_PROTOCOL.md](EVALUATION_PROTOCOL.md). Empirical user-study metrics are intentionally excluded until human-subject trials are executed so no experimental data is fabricated.

## 8. Limitations & Future Scope

- **Current Limitations**: Local offline `DemoAIProvider` uses rule-based/curated templates when external LLM keys are absent; local hash embeddings favor lexical/n-gram similarity over deep multilingual semantics unless an embedding API is configured; Windows SAPI STT depends on host microphone hardware.
- **Future Scope**: Migrate SQLite to managed PostgreSQL using existing Alembic scripts, integrate local Whisper/ONNX speech models, add multi-student classroom analytics for instructors, and run controlled A/B/C student trials per `EVALUATION_PROTOCOL.md`.

## 9. Conclusion

AI Teacher demonstrates that pairing conversational AI with a persistent, deterministic interruption-aware finite state machine resolves lesson drift during mid-lesson questions while delivering an integrated whiteboard, voice, RAG, quiz, and progress-tracking educational experience.
