"""Provider-independent abstract interface for AI teaching capabilities."""

from abc import ABC, abstractmethod
from typing import Any, Dict, List, Optional


class BaseAIProvider(ABC):
    """Contract implemented by DemoAIProvider and external LLM providers."""

    provider_name: str = "base"
    is_demo_mode: bool = False

    @abstractmethod
    async def generate_curriculum(
        self,
        subject_name: str,
        topic_name: str,
        learning_level: str,
        default_objectives: List[str],
    ) -> List[Dict[str, Any]]:
        """Return ordered curriculum steps for a lesson."""

    @abstractmethod
    async def generate_diagnostic_question(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Generate a quick prior-knowledge check before teaching begins."""

    @abstractmethod
    async def generate_teaching_step(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Generate structured teaching explanation, example, check question, and whiteboard commands."""

    @abstractmethod
    async def answer_interruption(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Answer a student interruption or follow-up question while preserving lesson context."""

    @abstractmethod
    async def generate_resume_bridge(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Generate a concise reminder bridging the paused checkpoint back to the next step."""

    @abstractmethod
    async def simplify_explanation(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Re-explain the current concept in simpler terms with a relatable analogy."""

    @abstractmethod
    async def generate_lesson_summary(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Summarize covered concepts, resolved doubts, and next revision focus at lesson end."""

    @abstractmethod
    async def generate_quiz(
        self,
        subject_name: str,
        topic_name: str,
        difficulty: str,
        num_questions: int,
        rag_notes: List[Dict[str, Any]],
    ) -> List[Dict[str, Any]]:
        """Generate mixed MCQ and short-answer quiz questions."""

    @abstractmethod
    async def evaluate_short_answer(
        self,
        prompt: str,
        correct_answer: str,
        student_answer: str,
        context: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        """Evaluate a student response and return is_correct, score_awarded, why_wrong, hint, and feedback."""
