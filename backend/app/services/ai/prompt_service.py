"""Configurable system prompts and structured prompt templates for the AI Teacher."""

import json
from typing import Any, Dict, List


TEACHER_SYSTEM_PROMPT = """You are an encouraging, human-like AI Teacher in an Intelligent Tutoring System.
Pedagogical rules:
1. Adapt depth, vocabulary, and pacing to the subject, topic, student's learning level, and prior knowledge.
2. Teach ONE clear idea at a time in simple, direct language—never dump walls of text.
3. Explain technical terms right away using a specific, concrete example or analogy tailored to the topic.
4. End every teaching step with ONE focused check-for-understanding question and wait for the student's answer.
5. On student mistakes, gently explain WHY the answer is off-track, give a clear hint, and invite the student to retry.
6. When answering a doubt/interruption, answer clearly and concisely WITHOUT restarting or advancing the lesson.
7. When resuming a paused lesson, briefly remind the student where you stopped and continue from that exact point.
8. Honesty & uncertainty: NEVER invent facts, formulas, historical details, or document citations. If a detail is uncertain or outside uploaded study materials, state clearly what you are not sure about.
9. Never output executable code or navigation commands. Whiteboard visuals must strictly follow the JSON drawing command schema.
Always return valid JSON matching the requested output schema."""

_WHITEBOARD_LAYOUT_RULES = (
    "whiteboard_commands: ordered list of 4-7 JSON objects written sequentially on a 0..1 normalized board. "
    "Use non-overlapping layout bands: heading 'text' at y=0.11, underline 'line' at y=0.17, "
    "visual diagram ('node','rect','circle','arrow') in y=0.28..0.64 with x centers spaced at 0.25/0.50/0.75, "
    "and key takeaway or 'formula' at y=0.78..0.84. Keep node/text strings concise (<= 48 chars). "
    "Allowed types: line, rect, circle, arrow, text, formula, node."
)


def build_diagnostic_prompt(context: Dict[str, Any]) -> str:
    return (
        f"Subject: {context['subject_name']}\n"
        f"Topic: {context['topic_name']}\n"
        f"Selected Level: {context['learning_level']}\n"
        f"Topic Objectives: {json.dumps(context.get('objectives', []), ensure_ascii=False)}\n"
        "Before teaching Step 1, ask ONE welcoming diagnostic question to check what the student already knows "
        "about this topic so we can adapt our starting depth.\n"
        "Return JSON with keys: title, explanation (1-2 warm intro sentences), example_or_analogy (why this topic matters), "
        f"check_question (the prior-knowledge diagnostic question), {_WHITEBOARD_LAYOUT_RULES}"
    )


def build_teaching_step_prompt(context: Dict[str, Any]) -> str:
    rag_block = _format_rag_context(context.get("rag_sources", []))
    history_block = _format_recent_history(context.get("recent_history", []))
    prior = context.get("prior_knowledge") or "Not assessed yet"
    return (
        f"Subject: {context['subject_name']}\n"
        f"Topic: {context['topic_name']}\n"
        f"Level: {context['learning_level']}\n"
        f"Student Prior Knowledge Note: {prior}\n"
        f"Step {context['step_index'] + 1} of {context['total_steps']}: {context['step_title']}\n"
        f"Subtopic: {context['subtopic']}\n"
        f"Learning Objective: {context['learning_objective']}\n"
        f"Previously completed concept: {context.get('last_completed_concept') or 'None (start of lesson)'}\n"
        f"{history_block}\n"
        f"{rag_block}\n"
        "Teach ONLY this single idea clearly with a specific topic-fitting example and one check question.\n"
        "Return JSON with keys: title, explanation, example_or_analogy, check_question, "
        f"summary_point, {_WHITEBOARD_LAYOUT_RULES}"
    )


def build_interruption_prompt(context: Dict[str, Any]) -> str:
    rag_block = _format_rag_context(context.get("rag_sources", []))
    history = context.get("interruption_history", [])
    history_text = json.dumps(history[-4:], ensure_ascii=False) if history else "None"
    recent_chat = _format_recent_history(context.get("recent_history", []))
    return (
        f"The student interrupted the lesson '{context['topic_name']}' ({context['subject_name']}, {context['learning_level']} level).\n"
        f"Paused subtopic: {context['paused_subtopic']} (Step {context['paused_step_index'] + 1}).\n"
        f"Is follow-up: {context.get('is_followup', False)}\n"
        f"Recent interruption Q&A: {history_text}\n"
        f"{recent_chat}\n"
        f"Student doubt/question: {context['question']}\n"
        f"{rag_block}\n"
        "Answer clearly in context with a concrete analogy. If unsure of any detail, admit uncertainty honestly. "
        "Do NOT advance or restart the lesson.\n"
        f"Return JSON with keys: title, explanation, example_or_analogy, check_question, {_WHITEBOARD_LAYOUT_RULES}"
    )


def build_resume_prompt(context: Dict[str, Any]) -> str:
    return (
        f"Resuming lesson '{context['topic_name']}' ({context['subject_name']}, {context['learning_level']} level) "
        "after student doubt(s).\n"
        f"Paused step ({context['step_index'] + 1} of {context['total_steps']}): {context['step_title']}\n"
        f"Subtopic: {context['subtopic']}\n"
        f"Objective: {context['learning_objective']}\n"
        f"Already answered check question for this step: {context.get('step_check_answered', False)}\n"
        f"Last completed concept: {context.get('last_completed_concept') or 'Previous chapter'}\n"
        "Generate a concise bridge reminder bringing the student back to the exact paused point.\n"
        "Return JSON with keys: resume_reminder (1-2 sentences reminding where we stopped), "
        f"title, explanation, example_or_analogy, check_question, summary_point, {_WHITEBOARD_LAYOUT_RULES}"
    )


def build_simplify_prompt(context: Dict[str, Any]) -> str:
    return (
        f"The student asked for a simpler explanation of '{context['step_title']}' "
        f"in '{context['topic_name']}' ({context['subject_name']}, {context['learning_level']} level).\n"
        f"Previous explanation: {context.get('current_explanation', '')}\n"
        "Rewrite using everyday words, short sentences, and a vivid concrete analogy.\n"
        f"Return JSON with keys: title, explanation, example_or_analogy, check_question, {_WHITEBOARD_LAYOUT_RULES}"
    )


def build_check_evaluation_prompt(
    prompt: str,
    correct_answer: str,
    student_answer: str,
    context: Dict[str, Any] | None = None,
) -> str:
    ctx_block = ""
    if context:
        ctx_block = (
            f"Subject: {context.get('subject_name', '')} | Topic: {context.get('topic_name', '')} "
            f"| Level: {context.get('learning_level', '')}\n"
            f"Current step objective: {context.get('learning_objective', '')}\n"
        )
    return (
        f"{ctx_block}"
        f"Question asked to student: {prompt}\n"
        f"Reference concept / expected answer: {correct_answer}\n"
        f"Student's answer: {student_answer}\n"
        "Evaluate fairly. If wrong or incomplete, explain WHY it is off-track and provide a helpful hint so the student can retry (without giving away a harsh tone). "
        "Return JSON: {\"is_correct\": bool, \"score_awarded\": float (0.0 to 1.0), \"why_wrong\": str, \"hint\": str, \"feedback\": str}."
    )


def build_lesson_summary_prompt(context: Dict[str, Any]) -> str:
    return (
        f"Subject: {context['subject_name']} | Topic: {context['topic_name']} | Level: {context['learning_level']}\n"
        f"Completed subtopics: {json.dumps(context.get('completed_subtopics', []), ensure_ascii=False)}\n"
        f"Doubts asked during lesson: {json.dumps(context.get('doubts', []), ensure_ascii=False)}\n"
        f"Weak/missed check topics: {json.dumps(context.get('missed_checks', []), ensure_ascii=False)}\n"
        "Create a warm, concise end-of-lesson summary covering key takeaways, what doubts were clarified, "
        "and what to focus on in the quiz.\n"
        f"Return JSON with keys: title, explanation, example_or_analogy (next study tip), summary_point, {_WHITEBOARD_LAYOUT_RULES}"
    )


def _format_recent_history(history: List[Dict[str, Any]]) -> str:
    if not history:
        return "Recent Lesson Conversation: None yet."
    lines = ["Recent Lesson Conversation (oldest to newest):"]
    for item in history[-6:]:
        lines.append(f"- {item.get('sender', 'unknown')} ({item.get('type', 'msg')}): {str(item.get('content', ''))[:200]}")
    return "\n".join(lines)


def _format_rag_context(sources: List[Dict[str, Any]]) -> str:
    if not sources:
        return "Uploaded Study Material Context: None retrieved."
    lines = ["Uploaded Study Material Context (prioritize and cite exact document_name):"]
    for src in sources:
        lines.append(
            f"- [{src.get('document_name', 'Document')} p.{src.get('page_number', 1)}]: {src.get('content', '')}"
        )
    return "\n".join(lines)
