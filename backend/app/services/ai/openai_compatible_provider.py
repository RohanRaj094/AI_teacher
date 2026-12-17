"""OpenAI-compatible REST LLM provider (supports Gemini, Groq, OpenRouter, OpenAI, and local Ollama)."""

import json
import re
from typing import Any, Dict, List, Optional

import httpx

from app.core.config import Settings
from app.core.exceptions import ExternalProviderError
from app.services.ai.base_provider import BaseAIProvider
from app.services.ai.prompt_service import (
    TEACHER_SYSTEM_PROMPT,
    build_check_evaluation_prompt,
    build_diagnostic_prompt,
    build_interruption_prompt,
    build_lesson_summary_prompt,
    build_resume_prompt,
    build_simplify_prompt,
    build_teaching_step_prompt,
)


def _extract_json_object(raw_text: str) -> Dict[str, Any]:
    """Parse JSON even when an LLM wraps output in markdown code fences."""
    cleaned = raw_text.strip()
    fence_match = re.search(r"```(?:json)?\s*(\{.*?\})\s*```", cleaned, flags=re.DOTALL)
    if fence_match:
        cleaned = fence_match.group(1)
    else:
        start = cleaned.find("{")
        end = cleaned.rfind("}")
        if start != -1 and end > start:
            cleaned = cleaned[start : end + 1]
    return json.loads(cleaned)


class OpenAICompatibleProvider(BaseAIProvider):
    """Provider-independent client for any OpenAI-compatible Chat Completions API."""

    is_demo_mode = False

    def __init__(self, settings: Settings, is_local: bool = False) -> None:
        self.is_local = is_local
        self.provider_name = "ollama" if is_local else "openai_compatible"
        self.api_key = settings.AI_API_KEY.strip() or ("ollama" if is_local else "")
        base = settings.AI_BASE_URL.rstrip("/")
        if is_local and base == "https://api.openai.com/v1":
            base = "http://127.0.0.1:11434/v1"
        self.base_url = base
        self.model = settings.AI_MODEL
        self.timeout = settings.AI_TIMEOUT_SECONDS

    async def _chat_json(self, user_prompt: str, system_prompt: str = TEACHER_SYSTEM_PROMPT) -> Dict[str, Any]:
        if not self.api_key:
            raise ExternalProviderError(
                "AI_API_KEY is missing in backend/.env. Add a free-tier key (e.g., Google Gemini AI Studio, "
                "Groq, or OpenRouter), install local Ollama (AI_PROVIDER=ollama), or set AI_PROVIDER=demo."
            )

        url = f"{self.base_url}/chat/completions"
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }
        payload: Dict[str, Any] = {
            "model": self.model,
            "temperature": 0.3,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
        }
        if not self.is_local:
            payload["response_format"] = {"type": "json_object"}

        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                resp = await client.post(url, headers=headers, json=payload)
                if resp.status_code == 400 and "response_format" in payload:
                    # Some OpenAI-compatible free endpoints reject response_format; retry without it
                    payload.pop("response_format", None)
                    resp = await client.post(url, headers=headers, json=payload)
                resp.raise_for_status()
                data = resp.json()
        except httpx.HTTPError as exc:
            raise ExternalProviderError(f"AI provider request failed ({self.provider_name}): {exc}") from exc

        try:
            content = data["choices"][0]["message"]["content"]
            return _extract_json_object(content)
        except (KeyError, IndexError, json.JSONDecodeError, TypeError) as exc:
            raise ExternalProviderError(
                f"AI provider ({self.provider_name}) returned invalid structured JSON."
            ) from exc

    async def generate_curriculum(
        self,
        subject_name: str,
        topic_name: str,
        learning_level: str,
        default_objectives: List[str],
    ) -> List[Dict[str, Any]]:
        prompt = (
            f"Design a 4-step teaching syllabus for Subject='{subject_name}', Topic='{topic_name}', "
            f"Level='{learning_level}', Objectives={default_objectives}. Each step must cover ONE clear idea. "
            "Return JSON: {\"steps\": [{\"step_index\": 0, \"subtopic\": str, \"title\": str, "
            "\"learning_objective\": str, \"key_terms\": [str]}]}."
        )
        data = await self._chat_json(prompt)
        steps = data.get("steps", [])
        for idx, step in enumerate(steps):
            step["step_index"] = idx
        return steps

    async def generate_diagnostic_question(self, context: Dict[str, Any]) -> Dict[str, Any]:
        return await self._chat_json(build_diagnostic_prompt(context))

    async def generate_teaching_step(self, context: Dict[str, Any]) -> Dict[str, Any]:
        return await self._chat_json(build_teaching_step_prompt(context))

    async def answer_interruption(self, context: Dict[str, Any]) -> Dict[str, Any]:
        return await self._chat_json(build_interruption_prompt(context))

    async def generate_resume_bridge(self, context: Dict[str, Any]) -> Dict[str, Any]:
        return await self._chat_json(build_resume_prompt(context))

    async def simplify_explanation(self, context: Dict[str, Any]) -> Dict[str, Any]:
        return await self._chat_json(build_simplify_prompt(context))

    async def generate_lesson_summary(self, context: Dict[str, Any]) -> Dict[str, Any]:
        return await self._chat_json(build_lesson_summary_prompt(context))

    async def generate_quiz(
        self,
        subject_name: str,
        topic_name: str,
        difficulty: str,
        num_questions: int,
        rag_notes: List[Dict[str, Any]],
    ) -> List[Dict[str, Any]]:
        rag_text = json.dumps(rag_notes[:3], ensure_ascii=False) if rag_notes else "None"
        prompt = (
            f"Create {num_questions} mixed MCQ and short-answer quiz questions for {subject_name} -> {topic_name} "
            f"at {difficulty} level. Study notes context: {rag_text}. "
            "Return JSON: {\"questions\": [{\"question_type\": \"mcq\"|\"short_answer\", "
            "\"prompt\": str, \"options_json\": [str], \"correct_answer\": str, \"hint\": str, \"explanation\": str}]}."
        )
        data = await self._chat_json(prompt)
        return data.get("questions", [])

    async def evaluate_short_answer(
        self,
        prompt: str,
        correct_answer: str,
        student_answer: str,
        context: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        return await self._chat_json(
            build_check_evaluation_prompt(prompt, correct_answer, student_answer, context)
        )
