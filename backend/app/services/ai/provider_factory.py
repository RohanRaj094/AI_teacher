"""Factory selecting the configured AI provider cleanly."""

from app.core.config import get_settings
from app.services.ai.base_provider import BaseAIProvider
from app.services.ai.demo_provider import DemoAIProvider
from app.services.ai.openai_compatible_provider import OpenAICompatibleProvider


def get_ai_provider() -> BaseAIProvider:
    """Return the configured AI provider instance."""
    settings = get_settings()
    prov = settings.AI_PROVIDER.strip().lower()
    if prov in ("openai_compatible", "ollama"):
        return OpenAICompatibleProvider(settings, is_local=(prov == "ollama"))
    return DemoAIProvider()
