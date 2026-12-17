# Database Design — AI Teacher

## 1. Entity-Relationship Diagram

```mermaid
erDiagram
    USERS ||--o{ LESSONS : "starts"
    USERS ||--o{ DOCUMENTS : "uploads"
    USERS ||--o{ QUIZ_ATTEMPTS : "submits"
    USERS ||--o{ STUDENT_PROGRESS : "tracks"

    SUBJECTS ||--o{ TOPICS : "contains"
    TOPICS ||--o{ LESSONS : "instantiates"
    TOPICS ||--o{ QUIZZES : "assessed_by"
    TOPICS ||--o{ STUDENT_PROGRESS : "measured_in"

    LESSONS ||--|| LESSON_STATES : "has_current"
    LESSONS ||--o{ LESSON_STATE_SNAPSHOTS : "checkpoints"
    LESSONS ||--o{ CONVERSATION_MESSAGES : "logs"
    LESSONS ||--o{ INTERRUPTION_RECORDS : "records"
    LESSONS ||--o{ WHITEBOARD_SNAPSHOTS : "saves"
    LESSONS ||--o{ QUIZZES : "generates"

    DOCUMENTS ||--o{ DOCUMENT_CHUNKS : "splits_into"
    QUIZZES ||--o{ QUIZ_QUESTIONS : "contains"
    QUIZZES ||--o{ QUIZ_ATTEMPTS : "taken_in"
```

## 2. Core Tables (14 Entities)

1. **`users`**: `id`, `email`, `full_name`, `hashed_password`, `preferred_level`, `is_active`, `created_at`, `updated_at`
2. **`subjects`**: `id`, `slug`, `name`, `description`, `icon_name`, `sort_order`, `created_at`
3. **`topics`**: `id`, `subject_id` (FK), `slug`, `name`, `description`, `estimated_minutes`, `default_objectives_json`, `sort_order`
4. **`lessons`**: `id`, `user_id` (FK), `topic_id` (FK), `learning_level`, `title`, `status`, `started_at`, `completed_at`, `updated_at`
5. **`lesson_states`**: `id`, `lesson_id` (FK, unique), `fsm_state`, `curriculum_json`, `current_subtopic`, `current_step_index`, `total_steps`, `completed_steps_json`, `pending_steps_json`, `last_completed_concept`, `current_explanation`, `last_request_id`, `last_response_json`, `updated_at`
6. **`lesson_state_snapshots`**: `id`, `lesson_id` (FK), `fsm_state`, `step_index`, `subtopic`, `snapshot_reason`, `state_payload_json`, `created_at`
7. **`conversation_messages`**: `id`, `lesson_id` (FK), `sender` (`student` | `teacher` | `system`), `message_type` (`teaching` | `interruption` | `followup` | `resume_bridge` | `simplification`), `content`, `structured_payload_json`, `sources_json`, `step_index`, `created_at`
8. **`interruption_records`**: `id`, `lesson_id` (FK), `paused_subtopic`, `paused_step_index`, `question_text`, `answer_text`, `followup_count`, `status` (`open` | `resolved`), `created_at`, `resolved_at`
9. **`documents`**: `id`, `user_id` (FK), `topic_id` (nullable FK), `filename`, `original_filename`, `file_path`, `file_size_bytes`, `mime_type`, `page_count`, `chunk_count`, `status`, `created_at`
10. **`document_chunks`**: `id`, `document_id` (FK), `chunk_index`, `page_number`, `content`, `embedding_json`, `token_estimate`, `created_at`
11. **`quizzes`**: `id`, `topic_id` (FK), `lesson_id` (nullable FK), `user_id` (FK), `title`, `difficulty`, `total_questions`, `created_at`
12. **`quiz_questions`**: `id`, `quiz_id` (FK), `question_index`, `question_type` (`mcq` | `short_answer`), `prompt`, `options_json`, `correct_answer`, `hint`, `explanation`
13. **`quiz_attempts`**: `id`, `quiz_id` (FK), `user_id` (FK), `answers_json`, `feedback_json`, `score`, `max_score`, `accuracy_pct`, `submitted_at`
14. **`student_progress`**: `id`, `user_id` (FK), `topic_id` (FK), `lessons_started`, `lessons_completed`, `best_quiz_accuracy`, `latest_quiz_accuracy`, `interruption_count`, `is_weak_topic`, `mastery_status`, `last_activity_at`
15. **`whiteboard_snapshots`**: `id`, `lesson_id` (FK), `step_index`, `title`, `student_strokes_json`, `ai_commands_json`, `created_at`, `updated_at`
