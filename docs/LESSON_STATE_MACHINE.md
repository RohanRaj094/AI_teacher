# Interruption-Aware Lesson State Machine

## 1. Purpose

Traditional LLM tutors treat a lesson as an unstructured chat stream. When a student interrupts with side questions or follow-ups, the LLM often loses track of the original syllabus, repeats already taught concepts, or restarts from the beginning.

Our **Lesson State Engine** solves this via a deterministic finite state machine (FSM) persisted in SQLite/PostgreSQL alongside an immutable snapshot history.

## 2. States

| State | Meaning |
|---|---|
| `IDLE` | Lesson created with syllabus plan, teaching has not started yet. |
| `TEACHING` | AI Teacher is actively delivering the current teaching step. |
| `INTERRUPTED` | Student triggered an interruption; exact lesson cursor & pending content are checkpointed. |
| `ANSWERING_QUESTION` | AI Teacher is answering the student's interruption or follow-up question in context. |
| `WAITING_TO_RESUME` | Question answered; lesson remains paused awaiting either another follow-up or a resume command. |
| `RESUMING` | System restores checkpoint, generates a brief context bridge reminder, and transitions cleanly back to `TEACHING`. |
| `COMPLETED` | All planned teaching steps are finished; ready for quiz/review. |

## 3. State Transition Diagram

```mermaid
stateDiagram-v2
    [*] --> IDLE : create_lesson()
    IDLE --> TEACHING : start_lesson()
    TEACHING --> TEACHING : advance_step() / repeat / simplify
    TEACHING --> INTERRUPTED : interrupt(question)
    TEACHING --> COMPLETED : complete_final_step()

    INTERRUPTED --> ANSWERING_QUESTION : process_interruption()
    ANSWERING_QUESTION --> WAITING_TO_RESUME : answer_delivered()

    WAITING_TO_RESUME --> ANSWERING_QUESTION : ask_followup(question)
    WAITING_TO_RESUME --> RESUMING : resume_lesson()
    WAITING_TO_RESUME --> COMPLETED : finish_early()

    RESUMING --> TEACHING : bridge_delivered()
    COMPLETED --> [*]
```

## 4. Checkpoint & Resumption Invariants

1. **Non-Destructive Interruption**:
   - Transitioning `TEACHING -> INTERRUPTED` writes `paused_subtopic`, `paused_step_index`, `completed_steps`, `pending_steps`, `last_completed_concept`, and `saved_explanation` into `lesson_states` and creates an `InterruptionRecord`.
   - Follow-up questions (`WAITING_TO_RESUME -> ANSWERING_QUESTION -> WAITING_TO_RESUME`) append only to `interruption_records` and `conversation_messages` (tagged `message_role_context='interruption'`), **never mutating** `paused_step_index`, `completed_steps`, or `pending_steps`.
2. **Exact Continuation**:
   - On `resume_lesson()`, the engine loads the saved checkpoint, transitions `WAITING_TO_RESUME -> RESUMING -> TEACHING`, outputs a short reminder (*"Earlier we completed X and stopped at Y..."*), and delivers the exact next teaching step (`paused_step_index + 1` if current step was delivered, or re-anchors cleanly without skipping or repeating completed steps).
3. **Idempotency & Retry Safety**:
   - Every state-mutating request accepts an optional `client_request_id`. Duplicate requests with the same `client_request_id` on the same lesson return the cached response without advancing `current_step_index` twice.
4. **Invalid Transition Rejection**:
   - Attempting e.g. `resume_lesson()` from `TEACHING` or `COMPLETED`, or `advance_step()` while `WAITING_TO_RESUME`, raises `InvalidStateTransitionError` (HTTP 409 Conflict) with the current state and allowed actions.
