# Live Demonstration Workflow — AI Teacher

## Step-by-Step Evaluation Script (5–7 Minutes)

1. **Launch Backend & Flutter Client**:
   - Start FastAPI (`uvicorn app.main:app --port 8000`) and open Swagger at `http://127.0.0.1:8000/docs` to show live OpenAPI contracts.
   - Launch Flutter desktop app (`flutter run -d windows`).
2. **Instant Demo Student Login & Empty-State Dashboard**:
   - Click **Instant Demo Student Sign-In**.
   - Show the Student Dashboard computing live counts from SQLite (0 lessons started initially, no fake stats).
3. **Select Subject, Topic & Level**:
   - Navigate to **Subjects → Physics → Laws of Motion (Beginner)**.
   - Click **Start New (Beginner)** → opens the 3-panel **AI Teacher** screen (Syllabus left, Conversation center, Digital Whiteboard right).
4. **Demonstrate Step-by-Step Teaching + Whiteboard Sync**:
   - Click **Start Lesson** (`IDLE → TEACHING`, Step 1/5). Point out the rendered concept map on the whiteboard.
   - Click **Next Teaching Step** → advances to Step 2/5: **Newton's First Law & Inertia**, updating the whiteboard with a force-balance diagram and `Sum(F) = 0 => a = 0`.
5. **Demonstrate Interruption-Aware Lesson Continuity (Core Innovation)**:
   - While on Step 2 (**Newton's First Law**), type or speak:
     `"Can you explain inertia with a real-life example?"`
   - Show the status badge immediately switch to **PAUSED (WAITING TO RESUME)** while Step 2 stays highlighted in the syllabus.
   - Ask a follow-up question:
     `"Why do passengers lean forward when a bus brakes?"`
   - Show the AI answers clearly without altering `current_step_index` or `completed_steps`.
   - Click **Continue Lesson** → show the green resume-bridge reminder (*"Before your question(s), we finished 'Newton's First Law & Inertia'..."*) and seamless continuation to Step 3 (**Newton's Second Law: F = ma**)!
6. **Demonstrate Whiteboard Annotation & Saving**:
   - Draw a vector arrow or note on the whiteboard, test **Undo/Redo**, and click **Save Whiteboard**.
7. **Demonstrate Study Material RAG**:
   - Open **Materials**, upload a Physics PDF, search it, and ask an interruption question grounded in that PDF (showing the cited PDF filename and page number in chat).
8. **Demonstrate Quiz & Weak-Topic Progress Analytics**:
   - Open **Quizzes**, generate a `Laws of Motion` quiz, reveal a **Hint**, submit answers, and navigate to **Progress** to show the updated `fl_chart` accuracy bar chart, weak-topic flagging (if `< 70%`), and interruption counts.
