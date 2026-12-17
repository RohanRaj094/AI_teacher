"""Tests for Step 1: AI Provider routing, OpenAI-compatible JSON parsing, and pedagogical prompts."""

import asyncio
import json

import httpx
import pytest

from app.core.config import Settings
from app.core.exceptions import ExternalProviderError
from app.services.ai.demo_provider import DemoAIProvider
from app.services.ai.openai_compatible_provider import OpenAICompatibleProvider, _extract_json_object
from app.services.ai.prompt_service import (
    TEACHER_SYSTEM_PROMPT,
    build_check_evaluation_prompt,
    build_teaching_step_prompt,
)
from app.services.ai.provider_factory import get_ai_provider


def test_system_prompt_includes_honesty_and_pedagogical_rules() -> None:
    lower = TEACHER_SYSTEM_PROMPT.lower()
    assert "never invent" in lower or "admit uncertainty" in lower or "not sure" in lower
    assert "one clear idea" in lower
    assert "hint" in lower


def test_teaching_prompt_includes_subject_level_step_and_history() -> None:
    prompt = build_teaching_step_prompt(
        {
            "subject_name": "Mathematics",
            "topic_name": "Differential Calculus",
            "learning_level": "Intermediate",
            "prior_knowledge": "Knows slope of a line",
            "step_index": 1,
            "total_steps": 4,
            "subtopic": "Derivative as Rate of Change",
            "step_title": "Instantaneous Slope",
            "learning_objective": "Interpret dy/dx geometrically",
            "last_completed_concept": "Limits",
            "recent_history": [{"sender": "student", "type": "check_answer", "content": "rise over run"}],
            "rag_sources": [],
        }
    )
    assert "Mathematics" in prompt
    assert "Intermediate" in prompt
    assert "Step 2 of 4" in prompt
    assert "Knows slope of a line" in prompt
    assert "rise over run" in prompt
    assert "non-overlapping layout bands" in prompt


def test_extract_json_object_handles_markdown_fences() -> None:
    fenced = 'Here is the JSON:\n```json\n{"title": "Derivative", "explanation": "Slope"}\n```'
    parsed = _extract_json_object(fenced)
    assert parsed["title"] == "Derivative"
    assert parsed["explanation"] == "Slope"


def test_provider_factory_routes_demo_ollama_and_cloud(monkeypatch) -> None:
    from app.core import config

    monkeypatch.setenv("AI_PROVIDER", "demo")
    config.get_settings.cache_clear()
    assert isinstance(get_ai_provider(), DemoAIProvider)

    monkeypatch.setenv("AI_PROVIDER", "ollama")
    monkeypatch.setenv("AI_BASE_URL", "https://api.openai.com/v1")
    config.get_settings.cache_clear()
    prov = get_ai_provider()
    assert isinstance(prov, OpenAICompatibleProvider)
    assert prov.provider_name == "ollama"
    assert prov.base_url == "http://127.0.0.1:11434/v1"

    monkeypatch.setenv("AI_PROVIDER", "openai_compatible")
    monkeypatch.setenv("AI_API_KEY", "")
    config.get_settings.cache_clear()
    cloud_missing = get_ai_provider()
    assert isinstance(cloud_missing, OpenAICompatibleProvider)
    with pytest.raises(ExternalProviderError):
        asyncio.run(cloud_missing.generate_diagnostic_question({"subject_name": "Physics", "topic_name": "Motion", "learning_level": "Beginner"}))

    # Restore clean demo env for subsequent tests
    monkeypatch.setenv("AI_PROVIDER", "demo")
    config.get_settings.cache_clear()


def test_openai_compatible_provider_parses_mocked_http_response(monkeypatch) -> None:
    settings = Settings(
        AI_PROVIDER="openai_compatible",
        AI_API_KEY="test-free-key",
        AI_BASE_URL="https://generativelanguage.googleapis.com/v1beta/openai",
        AI_MODEL="gemini-2.5-flash",
    )
    provider = OpenAICompatibleProvider(settings)

    class _FakeResp:
        status_code = 200

        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return {
                "choices": [
                    {
                        "message": {
                            "content": json.dumps(
                                {
                                    "is_correct": False,
                                    "score_awarded": 0.0,
                                    "why_wrong": "Missing mass division.",
                                    "hint": "Divide force by mass.",
                                    "feedback": "Try a = F / m.",
                                }
                            )
                        }
                    }
                ]
            }

    class _FakeClient:
        def __init__(self, *args, **kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args) -> None:
            return None

        async def post(self, *args, **kwargs):
            return _FakeResp()

    monkeypatch.setattr(httpx, "AsyncClient", _FakeClient)
    res = asyncio.run(
        provider.evaluate_short_answer(
            prompt="Find acceleration for 20N and 4kg",
            correct_answer="5 m/s^2",
            student_answer="80",
            context={"subject_name": "Physics", "topic_name": "Laws of Motion", "learning_level": "Beginner"},
        )
    )
    assert res["is_correct"] is False
    assert res["hint"] == "Divide force by mass."
    assert "Physics" in build_check_evaluation_prompt("q", "a", "s", {"subject_name": "Physics", "topic_name": "Motion", "learning_level": "Beginner"})
