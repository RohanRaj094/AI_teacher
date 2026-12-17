# API Specification — AI Teacher Backend

Base URL: `/api/v1`

## 1. Health & System
- `GET /api/v1/health` — Service status, AI provider mode (`demo` or configured provider), DB status.

## 2. Authentication & Users (`/auth`)
- `POST /api/v1/auth/register` — Register a student account, returns JWT + user profile.
- `POST /api/v1/auth/login` — Authenticate with email/password, returns JWT + user profile.
- `POST /api/v1/auth/demo-login` — Sign in as the seeded demo student for instant evaluation.
- `GET /api/v1/auth/me` — Get current authenticated student profile.
- `PATCH /api/v1/auth/me` — Update profile (`full_name`, `preferred_level`).

## 3. Subjects & Topics (`/subjects`)
- `GET /api/v1/subjects` — List subjects with topic counts.
- `GET /api/v1/subjects/{subject_id}/topics` — List topics for a subject.
- `GET /api/v1/subjects/topics/{topic_id}` — Get topic details & default objectives.

## 4. Lessons (`/lessons`)
- `POST /api/v1/lessons` — Create a lesson (`topic_id`, `learning_level`) with generated structured syllabus.
- `GET /api/v1/lessons` — List student's lessons (filterable by status/topic).
- `GET /api/v1/lessons/{lesson_id}` — Get full lesson details, current state, messages, interruptions, latest whiteboard.
- `GET /api/v1/lessons/{lesson_id}/progress` — Get step progress, state history snapshots, and interruption records.
- `POST /api/v1/lessons/{lesson_id}/complete` — Mark lesson completed.

## 5. AI Teacher & Interruption Engine (`/teacher`)
- `POST /api/v1/teacher/lessons/{lesson_id}/diagnostic` — Deliver an optional prior-knowledge warm-up question while remaining in `IDLE` state.
- `POST /api/v1/teacher/lessons/{lesson_id}/start` — Transition `IDLE -> TEACHING`, deliver Step 1 (accepts optional `prior_knowledge` text to tailor the explanation).
- `POST /api/v1/teacher/lessons/{lesson_id}/next` — Advance to next teaching step (`TEACHING -> TEACHING` or `COMPLETED`). Supports `client_request_id` idempotency.
- `POST /api/v1/teacher/lessons/{lesson_id}/interrupt` — Save lesson checkpoint (`TEACHING -> INTERRUPTED -> ANSWERING_QUESTION -> WAITING_TO_RESUME`) and answer student's question.
- `POST /api/v1/teacher/lessons/{lesson_id}/followup` — Answer follow-up question (`WAITING_TO_RESUME -> ANSWERING_QUESTION -> WAITING_TO_RESUME`) without altering saved lesson cursor.
- `POST /api/v1/teacher/lessons/{lesson_id}/resume` — Restore saved checkpoint (`WAITING_TO_RESUME -> RESUMING -> TEACHING`). Set `stay_on_step=true` to return to the exact paused teaching step, or `false` to advance to the next step.
- `POST /api/v1/teacher/lessons/{lesson_id}/simplify` — Re-explain current step at simpler reading level with analogy.
- `POST /api/v1/teacher/lessons/{lesson_id}/repeat` — Re-explain current step again clearly.
- `POST /api/v1/teacher/lessons/{lesson_id}/check-answer` — Evaluate a student's answer to the current step's quick-check question (`is_correct`, `why_wrong`, `hint`, `can_retry`, `attempt_number`, `feedback`) without mutating lesson step progress.
- `POST /api/v1/teacher/lessons/{lesson_id}/stream/{action}` — Execute validated state-machine action (`diagnostic`, `start`, `next`, `interrupt`, `followup`, `resume`, `simplify`, `repeat`) and stream progressive explanation chunks via Server-Sent Events (`text/event-stream`).
- `WS /api/v1/teacher/ws/{lesson_id}?token=<jwt>` — Authenticated real-time lesson state stream with initial state sync and `ping`/`pong` keepalive.

## 6. Interactive Whiteboard (`/whiteboard`)
- `GET /api/v1/whiteboard/lessons/{lesson_id}` — Get latest whiteboard snapshot for lesson.
- `POST /api/v1/whiteboard/lessons/{lesson_id}` — Save student strokes + AI commands snapshot for a step.
- `GET /api/v1/whiteboard/lessons/{lesson_id}/snapshots` — List historical whiteboard snapshots for lesson.

## 7. Voice (`/voice`)
- `GET /api/v1/voice/capabilities` — Report configured STT/TTS capabilities & fallback status.
- `POST /api/v1/voice/stt` — Transcribe uploaded audio (WAV/WEBM/MP3) when STT provider configured, or return structured fallback info.
- `POST /api/v1/voice/tts` — Synthesize speech audio (WAV/MP3) when TTS provider configured, or return structured fallback metadata for client-side/browser TTS.

## 8. Study Materials & RAG (`/documents`)
- `POST /api/v1/documents/upload` — Upload PDF (validated mime/extension & max size), extract text, chunk, embed, index.
- `GET /api/v1/documents` — List uploaded documents for student.
- `DELETE /api/v1/documents/{document_id}` — Delete document, chunks, and vector entries.
- `POST /api/v1/documents/search` — Semantic search across uploaded study materials returning ranked chunks + citations.

## 9. Quiz & Assessment (`/quizzes`)
- `POST /api/v1/quizzes/generate` — Generate a mixed MCQ + short-answer quiz for a topic/lesson.
- `GET /api/v1/quizzes/topic/{topic_id}` — List quizzes for a topic.
- `GET /api/v1/quizzes/{quiz_id}` — Get quiz questions (without leaking answers during active attempt if requested).
- `POST /api/v1/quizzes/{quiz_id}/submit` — Submit answers, evaluate & score, store attempt, update weak-topic progress.
- `GET /api/v1/quizzes/{quiz_id}/results` — Retrieve past attempts and detailed explanations.

## 10. Progress & Dashboard (`/progress`)
- `GET /api/v1/progress/dashboard` — Aggregated dashboard payload computed strictly from database records.
- `GET /api/v1/progress/weak-topics` — Topics flagged weak based on quiz accuracy & interruption frequency.
- `GET /api/v1/progress/summary` — Per-subject and per-topic progress breakdown.
