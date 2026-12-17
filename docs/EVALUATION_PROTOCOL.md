# Experimental Evaluation Protocol — AI Teacher

## 1. Research Hypothesis

Separating pedagogical state ownership from LLM conversation buffers via a deterministic interruption-aware finite state machine (`LessonStateEngine`) improves **lesson-resumption accuracy**, **topic completion continuity**, and **student conceptual retention** compared to stateless or unstructured conversational chatbots.

## 2. Experimental Conditions

| Condition | Description | Modules Enabled |
|---|---|---|
| **Condition A (Baseline)** | Unstructured text-only conversational AI chatbot | Standard single-stream Q&A without saved lesson cursor or structured syllabus |
| **Condition B (Continuity-Aware Text)** | AI Teacher with deterministic interruption-aware state machine and adaptive explanations | `LessonStateEngine`, syllabus stepper, interruption/follow-up isolation, resume bridge, quiz & weak-topic analytics |
| **Condition C (Full Multimodal ITS)** | AI Teacher with lesson continuity, interactive digital whiteboard, voice interaction, and RAG | All Condition B features + `CustomPainter` whiteboard diagrams + Windows/Client TTS & STT + PDF RAG grounding |

## 3. Evaluation Metrics

1. **Pre-Test and Post-Test Learning Gain**:
   - Normalized learning gain computed from standardized topic pre-test and post-test scores collected during controlled trials:
     $$g = \frac{\text{Post\%} - \text{Pre\%}}{100 - \text{Pre\%}}$$
2. **Lesson-Resumption Success Rate (%)**:
   - Percentage of interruption episodes (1, 2, or 3+ consecutive interruptions + follow-ups) after which the tutor resumes at the exact next planned teaching step without skipping or restarting.
3. **Explanation Correctness (Rubric 1–5)**:
   - Expert/faculty review of technical accuracy, clarity, and alignment with level (`Beginner` / `Intermediate` / `Advanced`).
4. **End-to-End Response Time (ms)**:
   - API turn latency for teaching step generation, interruption answering, RAG retrieval, and lesson resumption.
5. **Student Usability Feedback (SUS / Likert 1–5)**:
   - Perceived clarity of lesson status (`TEACHING` vs `PAUSED`), ease of interrupting, usefulness of whiteboard visuals, and confidence resuming.

## 4. Data Collection Procedure (No Fabricated Results)

1. Recruit student participants and randomly assign or counterbalance across Conditions A, B, and C using identical topics (e.g., *Physics — Laws of Motion*, *CS — Trees & Graph Algorithms*).
2. Administer a 5-question pre-test prior to tutoring.
3. Instruct students to complete the guided lesson while asking at least two unplanned mid-lesson interruption questions and one follow-up question.
4. Record `lesson_state_snapshots`, `interruption_records`, API response latencies, and post-test scores directly from the backend database.
5. Analyze and report only actually collected participant measurements.
