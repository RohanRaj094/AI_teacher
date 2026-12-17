"""Deterministic, pedagogically structured Demo AI Provider for offline testing without paid API keys."""

import re
from typing import Any, Dict, List, Optional

from app.services.ai.base_provider import BaseAIProvider


_CURATED_LESSONS: Dict[str, List[Dict[str, Any]]] = {
    "Laws of Motion": [
        {
            "subtopic": "Introduction & Learning Objectives",
            "title": "Why Objects Move (or Stay Still)",
            "learning_objective": "Understand what forces do and preview Newton's three laws of motion.",
            "key_terms": ["Force", "Net Force", "Mass", "Equilibrium"],
            "explanation": (
                "Welcome! Today we are exploring Laws of Motion. In everyday life, it seems like moving things "
                "naturally slow down on their own. Sir Isaac Newton showed that objects actually keep doing whatever "
                "they are doing unless an unbalanced external force acts on them."
            ),
            "example_or_analogy": (
                "Imagine sliding a hockey puck across rough carpet versus smooth ice. On ice there is very little "
                "friction, so the puck glides much farther—showing motion does not need a continuous push to continue."
            ),
            "check_question": "If friction and air resistance were completely zero, what would happen to a rolling ball?",
            "summary_point": "A force changes motion; balanced forces keep velocity constant.",
            "whiteboard_commands": [
                {"type": "node", "position": {"x": 0.5, "y": 0.16}, "width": 0.46, "height": 0.12, "text": "Newton's Laws of Motion", "color": "#1E3A8A", "fill_color": "#DBEAFE"},
                {"type": "node", "position": {"x": 0.2, "y": 0.48}, "width": 0.24, "height": 0.16, "text": "1st Law: Inertia", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "node", "position": {"x": 0.5, "y": 0.48}, "width": 0.24, "height": 0.16, "text": "2nd Law: F = ma", "color": "#7C2D12", "fill_color": "#FFEDD5"},
                {"type": "node", "position": {"x": 0.8, "y": 0.48}, "width": 0.24, "height": 0.16, "text": "3rd Law: Action-Reaction", "color": "#6D28D9", "fill_color": "#EDE9FE"},
                {"type": "arrow", "start": {"x": 0.42, "y": 0.22}, "end": {"x": 0.22, "y": 0.40}, "color": "#334155"},
                {"type": "arrow", "start": {"x": 0.5, "y": 0.22}, "end": {"x": 0.5, "y": 0.40}, "color": "#334155"},
                {"type": "arrow", "start": {"x": 0.58, "y": 0.22}, "end": {"x": 0.78, "y": 0.40}, "color": "#334155"},
            ],
        },
        {
            "subtopic": "Newton's First Law & Inertia",
            "title": "Newton's First Law (Law of Inertia)",
            "learning_objective": "Understand inertia and how mass measures resistance to changes in motion.",
            "key_terms": ["Inertia", "Rest", "Uniform Motion", "Unbalanced Force"],
            "explanation": (
                "Newton's First Law states that an object at rest stays at rest, and an object in motion continues "
                "moving at constant velocity, unless acted upon by a net external force. This natural tendency to "
                "resist changes in motion is called inertia. Greater mass means greater inertia."
            ),
            "example_or_analogy": (
                "When a stationary bus suddenly lurches forward, your feet move with the floor, but your upper body "
                "tends to stay behind—making you feel pushed backward."
            ),
            "check_question": "Which has more inertia: an empty shopping cart or a cart loaded with groceries?",
            "summary_point": "Inertia is an object's resistance to velocity changes and increases with mass.",
            "whiteboard_commands": [
                {"type": "text", "position": {"x": 0.5, "y": 0.12}, "text": "1st Law: Balanced Forces -> Constant Velocity", "color": "#0F172A"},
                {"type": "rect", "start": {"x": 0.38, "y": 0.38}, "width": 0.24, "height": 0.20, "color": "#1D4ED8", "fill_color": "#DBEAFE"},
                {"type": "text", "position": {"x": 0.5, "y": 0.48}, "text": "Mass m", "color": "#1E3A8A"},
                {"type": "arrow", "start": {"x": 0.16, "y": 0.48}, "end": {"x": 0.37, "y": 0.48}, "color": "#DC2626"},
                {"type": "text", "position": {"x": 0.25, "y": 0.42}, "text": "F_left = 10 N", "color": "#DC2626"},
                {"type": "arrow", "start": {"x": 0.84, "y": 0.48}, "end": {"x": 0.63, "y": 0.48}, "color": "#16A34A"},
                {"type": "text", "position": {"x": 0.75, "y": 0.42}, "text": "F_right = 10 N", "color": "#16A34A"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.74}, "text": "Sum(F) = 0  =>  a = 0 (Inertia preserved)", "color": "#0F766E"},
            ],
        },
        {
            "subtopic": "Newton's Second Law (F = ma)",
            "title": "Relating Force, Mass, and Acceleration",
            "learning_objective": "Apply F = ma to predict how net force and mass control acceleration.",
            "key_terms": ["Acceleration", "Net Force", "Newton (N)"],
            "explanation": (
                "Newton's Second Law quantifies motion changes: acceleration (a) is directly proportional to net force (F) "
                "and inversely proportional to mass (m). Mathematically, F = m * a, where 1 Newton accelerates 1 kg by 1 m/s^2."
            ),
            "example_or_analogy": (
                "If you push a bicycle and a car with the exact same effort, the bicycle accelerates rapidly because its "
                "mass is tiny compared to the car."
            ),
            "check_question": "If a net force of 20 N pushes a 4 kg box, what acceleration does the box experience?",
            "summary_point": "Net force produces acceleration inversely proportional to mass: a = F / m.",
            "whiteboard_commands": [
                {"type": "formula", "position": {"x": 0.5, "y": 0.16}, "text": "F_net = m x a   |   a = F_net / m", "color": "#7C2D12"},
                {"type": "rect", "start": {"x": 0.25, "y": 0.40}, "width": 0.20, "height": 0.18, "color": "#1D4ED8", "fill_color": "#DBEAFE"},
                {"type": "text", "position": {"x": 0.35, "y": 0.49}, "text": "m = 4 kg", "color": "#1E3A8A"},
                {"type": "arrow", "start": {"x": 0.46, "y": 0.49}, "end": {"x": 0.78, "y": 0.49}, "color": "#DC2626", "stroke_width": 3.5},
                {"type": "text", "position": {"x": 0.64, "y": 0.42}, "text": "F = 20 N -> a = 5 m/s^2", "color": "#DC2626"},
                {"type": "line", "start": {"x": 0.12, "y": 0.62}, "end": {"x": 0.88, "y": 0.62}, "color": "#475569"},
            ],
        },
        {
            "subtopic": "Newton's Third Law",
            "title": "Action and Reaction Force Pairs",
            "learning_objective": "Identify equal-and-opposite force pairs acting on two different bodies.",
            "key_terms": ["Action", "Reaction", "Interaction Pair"],
            "explanation": (
                "Newton's Third Law states that for every action force exerted by Object A on Object B, Object B exerts "
                "an equal and opposite reaction force on Object A. Crucially, these two forces act on different objects, "
                "which is why they do not cancel each other out."
            ),
            "example_or_analogy": (
                "When a rocket pushes hot exhaust gases downward, the gases push the rocket upward with equal force—allowing "
                "it to accelerate even in the vacuum of space."
            ),
            "check_question": "When you swim, you push water backward. Which force moves your body forward?",
            "summary_point": "Forces always occur in equal, opposite pairs acting on distinct objects.",
            "whiteboard_commands": [
                {"type": "circle", "center": {"x": 0.30, "y": 0.45}, "radius": 0.08, "color": "#1D4ED8", "fill_color": "#DBEAFE"},
                {"type": "text", "position": {"x": 0.30, "y": 0.45}, "text": "Body A", "color": "#1E3A8A"},
                {"type": "circle", "center": {"x": 0.70, "y": 0.45}, "radius": 0.08, "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "text", "position": {"x": 0.70, "y": 0.45}, "text": "Body B", "color": "#0F766E"},
                {"type": "arrow", "start": {"x": 0.39, "y": 0.42}, "end": {"x": 0.61, "y": 0.42}, "color": "#DC2626"},
                {"type": "text", "position": {"x": 0.50, "y": 0.34}, "text": "F_AB (Action)", "color": "#DC2626"},
                {"type": "arrow", "start": {"x": 0.61, "y": 0.49}, "end": {"x": 0.39, "y": 0.49}, "color": "#16A34A"},
                {"type": "text", "position": {"x": 0.50, "y": 0.57}, "text": "F_BA = -F_AB (Reaction)", "color": "#16A34A"},
            ],
        },
        {
            "subtopic": "Synthesis & Mastery Review",
            "title": "Connecting All Three Laws Together",
            "learning_objective": "Review how Newton's laws work as one unified framework for dynamics.",
            "key_terms": ["Dynamics", "Free-Body Diagram", "Momentum"],
            "explanation": (
                "Together, Newton's three laws explain all everyday motion: Law 1 defines equilibrium (zero net force), "
                "Law 2 measures acceleration when forces are unbalanced (F = ma), and Law 3 explains how objects exchange "
                "forces during every physical interaction."
            ),
            "example_or_analogy": (
                "Think of driving a car: your seatbelt guards against inertia (Law 1), the engine creates acceleration "
                "proportional to force over car mass (Law 2), and the tires push backward on the road so the road pushes "
                "the car forward (Law 3)."
            ),
            "check_question": "Ready to test your understanding with a short quiz on Laws of Motion?",
            "summary_point": "Completed all three Laws of Motion and ready for assessment.",
            "whiteboard_commands": [
                {"type": "formula", "position": {"x": 0.5, "y": 0.22}, "text": "1st: Sum(F)=0 -> v=const", "color": "#0F766E"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.44}, "text": "2nd: Sum(F) = m * a", "color": "#B45309"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.66}, "text": "3rd: F_AB = -F_BA", "color": "#6D28D9"},
            ],
        },
    ],
}


class DemoAIProvider(BaseAIProvider):
    """Offline educational AI Teacher engine (transparently marked Demo Mode)."""

    provider_name = "demo"
    is_demo_mode = True

    async def generate_curriculum(
        self,
        subject_name: str,
        topic_name: str,
        learning_level: str,
        default_objectives: List[str],
    ) -> List[Dict[str, Any]]:
        if topic_name in _CURATED_LESSONS:
            steps = _CURATED_LESSONS[topic_name]
            return [
                {
                    "step_index": idx,
                    "subtopic": s["subtopic"],
                    "title": s["title"],
                    "learning_objective": s["learning_objective"],
                    "key_terms": s["key_terms"],
                }
                for idx, s in enumerate(steps)
            ]

        obj1 = default_objectives[0] if len(default_objectives) > 0 else f"Understand core principles of {topic_name}"
        obj2 = default_objectives[1] if len(default_objectives) > 1 else f"Apply {topic_name} to practical problems"
        obj3 = default_objectives[2] if len(default_objectives) > 2 else f"Analyze edge cases and common pitfalls in {topic_name}"

        return [
            {
                "step_index": 0,
                "subtopic": "Introduction & Objectives",
                "title": f"Introduction to {topic_name}",
                "learning_objective": f"Preview why {topic_name} matters in {subject_name} ({learning_level} level).",
                "key_terms": [topic_name, subject_name, learning_level],
            },
            {
                "step_index": 1,
                "subtopic": "Core Concept & Intuition",
                "title": f"Core Foundations of {topic_name}",
                "learning_objective": obj1,
                "key_terms": ["Definition", "Mechanism", "Intuition"],
            },
            {
                "step_index": 2,
                "subtopic": "Worked Example & Application",
                "title": f"Applying {topic_name}",
                "learning_objective": obj2,
                "key_terms": ["Worked Example", "Model", "Application"],
            },
            {
                "step_index": 3,
                "subtopic": "Common Pitfalls & Summary",
                "title": f"Deepening & Summarizing {topic_name}",
                "learning_objective": obj3,
                "key_terms": ["Misconceptions", "Synthesis", "Review"],
            },
        ]

    async def generate_diagnostic_question(self, context: Dict[str, Any]) -> Dict[str, Any]:
        topic_name = context["topic_name"]
        subject_name = context["subject_name"]
        level = context["learning_level"]
        return {
            "title": f"Quick Warm-Up: {topic_name}",
            "explanation": (
                f"Before we jump into {topic_name} ({subject_name}, {level} level), let's see what you already know "
                "so I can pitch the examples at the right pace for you."
            ),
            "example_or_analogy": "Even a one-line guess or 'I'm totally new to this' helps me tailor the lesson!",
            "check_question": f"What comes to mind when you hear '{topic_name}', or have you studied any part of it before?",
            "whiteboard_commands": [
                {"type": "text", "position": {"x": 0.5, "y": 0.12}, "text": f"Warm-Up Check: {topic_name}", "color": "#1E3A8A"},
                {"type": "line", "start": {"x": 0.14, "y": 0.18}, "end": {"x": 0.86, "y": 0.18}, "color": "#93C5FD", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.5, "y": 0.44}, "width": 0.70, "height": 0.20, "text": f"What do you know about {topic_name}?", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "text", "position": {"x": 0.5, "y": 0.76}, "text": "Reply below—or click 'Begin Lesson' anytime!", "color": "#334155"},
            ],
        }

    async def generate_teaching_step(self, context: Dict[str, Any]) -> Dict[str, Any]:
        topic_name = context["topic_name"]
        step_index = context["step_index"]
        learning_level = context["learning_level"]
        rag_sources = context.get("rag_sources", [])

        if topic_name in _CURATED_LESSONS and step_index < len(_CURATED_LESSONS[topic_name]):
            base = dict(_CURATED_LESSONS[topic_name][step_index])
            if learning_level == "Advanced":
                base["explanation"] += (
                    " At an advanced level, pay close attention to vector directions, reference frames, "
                    "and differential rates of change."
                )
            elif learning_level == "Intermediate":
                base["explanation"] += (
                    " Try expressing this relationship symbolically and checking units on both sides."
                )
            base["explanation"] = self._append_rag_note(base["explanation"], rag_sources)
            return base

        subtopic = context["subtopic"]
        title = context["step_title"]
        objective = context["learning_objective"]
        explanation = (
            f"[{learning_level} Level] Let's focus on '{title}' under {topic_name}. "
            f"Our goal here is: {objective}. Break the concept into input, transformation, and outcome so "
            f"each piece connects logically to what we covered earlier."
        )
        explanation = self._append_rag_note(explanation, rag_sources)
        return {
            "title": title,
            "explanation": explanation,
            "example_or_analogy": (
                f"Think of {subtopic} like an everyday system: changing one variable predictably shifts the result "
                f"when you hold other factors steady."
            ),
            "check_question": f"In your own words, what is the main takeaway of '{title}'?",
            "summary_point": f"Covered {subtopic}: {objective}",
            "whiteboard_commands": [
                {"type": "text", "position": {"x": 0.5, "y": 0.12}, "text": f"Step {step_index + 1}: {title[:44]}", "color": "#1E3A8A"},
                {"type": "line", "start": {"x": 0.14, "y": 0.18}, "end": {"x": 0.86, "y": 0.18}, "color": "#93C5FD", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.5, "y": 0.31}, "width": 0.62, "height": 0.13, "text": f"{topic_name} -> {subtopic}", "color": "#1E3A8A", "fill_color": "#DBEAFE"},
                {"type": "node", "position": {"x": 0.27, "y": 0.56}, "width": 0.32, "height": 0.16, "text": "1. Core Principle", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "arrow", "start": {"x": 0.44, "y": 0.56}, "end": {"x": 0.56, "y": 0.56}, "color": "#334155", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.73, "y": 0.56}, "width": 0.32, "height": 0.16, "text": "2. Outcome / Effect", "color": "#6D28D9", "fill_color": "#EDE9FE"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.78}, "text": f"Key Goal: {objective[:58]}", "color": "#92400E"},
            ],
        }

    async def answer_interruption(self, context: Dict[str, Any]) -> Dict[str, Any]:
        question = context["question"].strip()
        q_lower = question.lower()
        topic_name = context["topic_name"]
        paused_subtopic = context["paused_subtopic"]
        is_followup = context.get("is_followup", False)
        rag_sources = context.get("rag_sources", [])

        prefix = "Great follow-up question!" if is_followup else f"Good question! Let's pause '{paused_subtopic}' for a moment to clarify this."

        wb_commands: List[Dict[str, Any]]
        if rag_sources:
            top = rag_sources[0]
            explanation = (
                f"{prefix} Based on your uploaded study material '{top['document_name']}' (page {top['page_number']}): "
                f"\"{top['content'][:320].strip()}\". Applying that directly to your question about '{question}', "
                f"the key idea stays grounded in {topic_name} without losing our lesson place."
            )
            analogy = f"Reference from {top['document_name']} supports this step directly."
            wb_commands = [
                {"type": "text", "position": {"x": 0.5, "y": 0.12}, "text": f"Source Note: {top['document_name']} (p.{top['page_number']})", "color": "#0F766E"},
                {"type": "line", "start": {"x": 0.14, "y": 0.18}, "end": {"x": 0.86, "y": 0.18}, "color": "#99F6E4", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.5, "y": 0.36}, "width": 0.78, "height": 0.20, "text": f"Q: {question[:62]}", "color": "#1E3A8A", "fill_color": "#EFF6FF"},
                {"type": "arrow", "start": {"x": 0.5, "y": 0.48}, "end": {"x": 0.5, "y": 0.58}, "color": "#0F766E"},
                {"type": "node", "position": {"x": 0.5, "y": 0.71}, "width": 0.82, "height": 0.20, "text": top['content'][:72].strip(), "color": "#0F766E", "fill_color": "#CCFBF1"},
            ]
        elif "inertia" in q_lower:
            explanation = (
                f"{prefix} Inertia is simply an object's 'stubbornness' against changing its state of motion. "
                "If something is sitting still, it resists starting to move; if it is already moving, it resists "
                "stopping or turning unless a force acts on it."
            )
            analogy = (
                "Real-life example: Imagine carrying a full cup of coffee while walking, and you suddenly stop. "
                "Your feet stop, but the coffee keeps moving forward because of inertia—spilling over the rim! "
                "Similarly, passengers lean forward when a bus brakes suddenly."
            )
            wb_commands = [
                {"type": "text", "position": {"x": 0.5, "y": 0.11}, "text": "Concept Note: Inertia (Real-Life Example)", "color": "#1E3A8A"},
                {"type": "line", "start": {"x": 0.12, "y": 0.17}, "end": {"x": 0.88, "y": 0.17}, "color": "#93C5FD", "stroke_width": 2.5},
                {"type": "rect", "start": {"x": 0.16, "y": 0.28}, "width": 0.24, "height": 0.22, "color": "#B45309", "fill_color": "#FEF3C7"},
                {"type": "text", "position": {"x": 0.28, "y": 0.39}, "text": "Coffee Cup", "color": "#92400E"},
                {"type": "arrow", "start": {"x": 0.42, "y": 0.35}, "end": {"x": 0.72, "y": 0.35}, "color": "#DC2626", "stroke_width": 3.0},
                {"type": "text", "position": {"x": 0.57, "y": 0.28}, "text": "Coffee keeps moving (v)", "color": "#DC2626"},
                {"type": "arrow", "start": {"x": 0.42, "y": 0.48}, "end": {"x": 0.20, "y": 0.48}, "color": "#16A34A", "stroke_width": 2.5},
                {"type": "text", "position": {"x": 0.34, "y": 0.56}, "text": "Feet stop suddenly", "color": "#16A34A"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.76}, "text": "Inertia = Resistance to change in velocity (more mass -> more inertia)", "color": "#0F766E"},
            ]
        elif "bus" in q_lower or "brake" in q_lower or "seatbelt" in q_lower:
            explanation = (
                f"{prefix} When a bus brakes, friction from the road stops the bus and the floor under your feet. "
                "However, your upper body has no horizontal braking force acting directly on it right away, so by "
                "inertia it keeps moving forward at the bus's previous speed until the seatbelt or your muscles pull it back."
            )
            analogy = "That's why seatbelts exist—they supply the external stopping force your upper body needs safely."
            wb_commands = [
                {"type": "text", "position": {"x": 0.5, "y": 0.11}, "text": "Why Passengers Lean Forward When Braking", "color": "#1E3A8A"},
                {"type": "line", "start": {"x": 0.12, "y": 0.17}, "end": {"x": 0.88, "y": 0.17}, "color": "#93C5FD", "stroke_width": 2.5},
                {"type": "circle", "center": {"x": 0.34, "y": 0.38}, "radius": 0.08, "color": "#1D4ED8", "fill_color": "#DBEAFE"},
                {"type": "text", "position": {"x": 0.34, "y": 0.38}, "text": "Body", "color": "#1E3A8A"},
                {"type": "arrow", "start": {"x": 0.44, "y": 0.38}, "end": {"x": 0.76, "y": 0.38}, "color": "#DC2626", "stroke_width": 3.0},
                {"type": "text", "position": {"x": 0.61, "y": 0.31}, "text": "Upper body continues at v", "color": "#DC2626"},
                {"type": "node", "position": {"x": 0.34, "y": 0.62}, "width": 0.34, "height": 0.12, "text": "Feet stop with bus floor", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.82}, "text": "Seatbelt supplies external F_stop safely", "color": "#7C2D12"},
            ]
        elif "f = ma" in q_lower or "second law" in q_lower or "acceleration" in q_lower:
            explanation = (
                f"{prefix} In F = ma, 'F' is the *net* (combined) force, not just one push. If two forces cancel out, "
                "net force is zero and acceleration is zero. Increasing mass for the same force shrinks acceleration."
            )
            analogy = "Pushing an empty suitcase vs a suitcase packed with books takes the same push—but the lighter one speeds up faster."
            wb_commands = [
                {"type": "text", "position": {"x": 0.5, "y": 0.11}, "text": "Clarifying Net Force in F = ma", "color": "#7C2D12"},
                {"type": "line", "start": {"x": 0.14, "y": 0.17}, "end": {"x": 0.86, "y": 0.17}, "color": "#FDBA74", "stroke_width": 2.5},
                {"type": "formula", "position": {"x": 0.5, "y": 0.30}, "text": "a = F_net / m", "color": "#7C2D12"},
                {"type": "node", "position": {"x": 0.28, "y": 0.55}, "width": 0.32, "height": 0.16, "text": "Small m -> Large a", "color": "#16A34A", "fill_color": "#DCFCE7"},
                {"type": "node", "position": {"x": 0.72, "y": 0.55}, "width": 0.32, "height": 0.16, "text": "Large m -> Small a", "color": "#DC2626", "fill_color": "#FEE2E2"},
                {"type": "text", "position": {"x": 0.5, "y": 0.80}, "text": "Balanced forces => F_net = 0 => a = 0", "color": "#334155"},
            ]
        elif "third law" in q_lower or "action" in q_lower or "reaction" in q_lower:
            explanation = (
                f"{prefix} Action and reaction forces are equal in size and opposite in direction, yet they never cancel "
                "because they act on *two different objects*."
            )
            analogy = "When you jump off a small boat onto a dock, you push the boat backward while the boat pushes you forward."
            wb_commands = [
                {"type": "text", "position": {"x": 0.5, "y": 0.11}, "text": "Why Action & Reaction Never Cancel", "color": "#6D28D9"},
                {"type": "line", "start": {"x": 0.14, "y": 0.17}, "end": {"x": 0.86, "y": 0.17}, "color": "#DDD6FE", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.26, "y": 0.45}, "width": 0.26, "height": 0.16, "text": "Object A (Boat)", "color": "#1E3A8A", "fill_color": "#DBEAFE"},
                {"type": "node", "position": {"x": 0.74, "y": 0.45}, "width": 0.26, "height": 0.16, "text": "Object B (You)", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "arrow", "start": {"x": 0.60, "y": 0.40}, "end": {"x": 0.40, "y": 0.40}, "color": "#DC2626"},
                {"type": "arrow", "start": {"x": 0.40, "y": 0.50}, "end": {"x": 0.60, "y": 0.50}, "color": "#16A34A"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.76}, "text": "Different bodies => forces do NOT cancel on one body!", "color": "#6D28D9"},
            ]
        else:
            explanation = (
                f"{prefix} Regarding '{question}' in {topic_name} ({paused_subtopic}): "
                "I'm running in offline Demo Mode without a live LLM model connected, so I can give you a conceptual "
                "framework here—for deep open-ended facts beyond the syllabus or uploaded PDFs, I cannot verify them "
                "offline and won't guess. Inside this step, focus on how the input condition drives the observed change."
            )
            analogy = (
                f"Think of it as a cause-and-effect check inside {paused_subtopic}: isolate one change at a time "
                "to see how the system responds."
            )
            wb_commands = [
                {"type": "text", "position": {"x": 0.5, "y": 0.12}, "text": f"Side Note (Paused at {paused_subtopic})", "color": "#B45309"},
                {"type": "line", "start": {"x": 0.14, "y": 0.18}, "end": {"x": 0.86, "y": 0.18}, "color": "#FDE68A", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.5, "y": 0.34}, "width": 0.78, "height": 0.16, "text": f"Q: {question[:62]}", "color": "#1E3A8A", "fill_color": "#EFF6FF"},
                {"type": "node", "position": {"x": 0.27, "y": 0.60}, "width": 0.32, "height": 0.15, "text": "Input Condition", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "arrow", "start": {"x": 0.44, "y": 0.60}, "end": {"x": 0.56, "y": 0.60}, "color": "#334155"},
                {"type": "node", "position": {"x": 0.73, "y": 0.60}, "width": 0.32, "height": 0.15, "text": "Observed Effect", "color": "#6D28D9", "fill_color": "#EDE9FE"},
                {"type": "text", "position": {"x": 0.5, "y": 0.82}, "text": "Checkpoint saved — ready for follow-up or Continue Lesson.", "color": "#0F766E"},
            ]

        return {
            "title": "Follow-up Clarification" if is_followup else "Answering Your Question",
            "explanation": explanation,
            "example_or_analogy": analogy,
            "check_question": "Does that clear up your question, or would you like another follow-up before we continue?",
            "whiteboard_commands": wb_commands,
        }

    async def generate_resume_bridge(self, context: Dict[str, Any]) -> Dict[str, Any]:
        last_concept = context.get("last_completed_concept") or context["paused_subtopic"]
        step_data = await self.generate_teaching_step(context)
        step_data["resume_reminder"] = (
            f"Welcome back to the lesson! Before your question(s), we finished '{last_concept}' "
            f"and paused right before Step {context['step_index'] + 1}: '{context['step_title']}'. "
            "Let's pick up seamlessly from here."
        )
        return step_data

    async def simplify_explanation(self, context: Dict[str, Any]) -> Dict[str, Any]:
        title = context["step_title"]
        topic = context["topic_name"]
        return {
            "title": f"Simpler View: {title}",
            "explanation": (
                f"Let's make '{title}' in {topic} super simple: ignore complex formulas for a moment. "
                "Think only about what happens first and what changes as a result. If nothing interferes, things stay "
                "predictable; when a strong push or change arrives, the system shifts proportionally."
            ),
            "example_or_analogy": (
                "Everyday picture: Imagine riding a bicycle on a flat road—you only speed up when you pedal harder "
                "than the wind and tire drag pushing back."
            ),
            "check_question": "Does this simpler picture feel clearer now?",
            "whiteboard_commands": [
                {"type": "node", "position": {"x": 0.25, "y": 0.48}, "width": 0.28, "height": 0.18, "text": "Cause / Input", "color": "#0F766E", "fill_color": "#CCFBF1"},
                {"type": "arrow", "start": {"x": 0.40, "y": 0.48}, "end": {"x": 0.60, "y": 0.48}, "color": "#1D4ED8"},
                {"type": "node", "position": {"x": 0.75, "y": 0.48}, "width": 0.28, "height": 0.18, "text": "Simple Effect", "color": "#1D4ED8", "fill_color": "#DBEAFE"},
            ],
        }

    async def generate_lesson_summary(self, context: Dict[str, Any]) -> Dict[str, Any]:
        topic = context["topic_name"]
        level = context["learning_level"]
        completed = context.get("completed_subtopics", [])
        doubts = context.get("doubts", [])
        missed = context.get("missed_checks", [])
        doubt_note = f" We also resolved {len(doubts)} doubt(s) along the way." if doubts else ""
        revisit_note = (
            f" Worth reviewing before the quiz: {', '.join(missed[:2])}."
            if missed
            else " You handled the check questions well—take the topic quiz next to lock in mastery!"
        )
        return {
            "title": f"Lesson Summary: {topic}",
            "explanation": (
                f"Great work completing '{topic}' ({level} level)! You covered {len(completed)} core chapter(s): "
                f"{', '.join(completed[:4])}.{doubt_note}"
            ),
            "example_or_analogy": revisit_note.strip(),
            "summary_point": f"Mastered {len(completed)} subtopics in {topic}",
            "whiteboard_commands": [
                {"type": "text", "position": {"x": 0.5, "y": 0.12}, "text": f"Summary: {topic}", "color": "#16A34A"},
                {"type": "line", "start": {"x": 0.14, "y": 0.18}, "end": {"x": 0.86, "y": 0.18}, "color": "#86EFAC", "stroke_width": 2.5},
                {"type": "node", "position": {"x": 0.5, "y": 0.44}, "width": 0.74, "height": 0.20, "text": f"Completed {len(completed)} Chapters • {len(doubts)} Doubt(s) Resolved", "color": "#166534", "fill_color": "#DCFCE7"},
                {"type": "formula", "position": {"x": 0.5, "y": 0.76}, "text": "Next Step: Take Topic Quiz -> Spot Weak Areas", "color": "#1E3A8A"},
            ],
        }

    async def generate_quiz(
        self,
        subject_name: str,
        topic_name: str,
        difficulty: str,
        num_questions: int,
        rag_notes: List[Dict[str, Any]],
    ) -> List[Dict[str, Any]]:
        if topic_name == "Laws of Motion":
            bank = [
                {
                    "question_type": "mcq",
                    "prompt": "Which property of a body measures its resistance to a change in its state of rest or motion?",
                    "options_json": ["Velocity", "Inertia (Mass)", "Acceleration", "Momentum"],
                    "correct_answer": "Inertia (Mass)",
                    "hint": "Recall Newton's First Law—heavier objects are harder to start or stop.",
                    "explanation": "Inertia is an object's tendency to resist velocity changes, quantified by its mass.",
                },
                {
                    "question_type": "mcq",
                    "prompt": "A net force of 24 N acts on a 6 kg object. What is its acceleration?",
                    "options_json": ["2 m/s^2", "4 m/s^2", "18 m/s^2", "144 m/s^2"],
                    "correct_answer": "4 m/s^2",
                    "hint": "Use Newton's Second Law: a = F / m.",
                    "explanation": "From F = ma, a = 24 N / 6 kg = 4 m/s^2.",
                },
                {
                    "question_type": "mcq",
                    "prompt": "Why don't action and reaction forces in Newton's Third Law cancel each other out?",
                    "options_json": [
                        "Because reaction is always smaller than action",
                        "Because they act on two different objects",
                        "Because friction eliminates reaction",
                        "Because they act in the same direction",
                    ],
                    "correct_answer": "Because they act on two different objects",
                    "hint": "Forces can only cancel if they act on the same free body.",
                    "explanation": "Action acts on Body B and reaction acts on Body A, so they affect different objects.",
                },
                {
                    "question_type": "short_answer",
                    "prompt": "Why do passengers lean forward when a moving bus suddenly applies its brakes?",
                    "options_json": [],
                    "correct_answer": "inertia keeps the upper body moving forward while the bus stops",
                    "hint": "Think about Newton's First Law acting on your feet vs your upper body.",
                    "explanation": "Due to inertia, the passenger's upper body tends to continue moving forward at the bus's prior speed while friction stops the bus and feet.",
                },
                {
                    "question_type": "mcq",
                    "prompt": "If the net force acting on a moving spacecraft in deep space becomes zero, what happens to it?",
                    "options_json": [
                        "It immediately stops",
                        "It slows down gradually",
                        "It continues moving at constant velocity in a straight line",
                        "It moves in a circle",
                    ],
                    "correct_answer": "It continues moving at constant velocity in a straight line",
                    "hint": "Zero net force means zero acceleration.",
                    "explanation": "By Newton's First Law, zero net force preserves constant speed and direction.",
                },
            ]
            return bank[:num_questions]

        questions = [
            {
                "question_type": "mcq",
                "prompt": f"At the {difficulty} level, what is the primary focus when studying {topic_name} in {subject_name}?",
                "options_json": [
                    f"Understanding foundational mechanisms and applying {topic_name} accurately",
                    "Memorizing unrelated definitions without context",
                    "Ignoring assumptions and boundary conditions",
                    "Avoiding worked examples",
                ],
                "correct_answer": f"Understanding foundational mechanisms and applying {topic_name} accurately",
                "hint": "Look for the option reflecting structured reasoning.",
                "explanation": f"Mastery of {topic_name} requires understanding core mechanisms and applying them carefully.",
            },
            {
                "question_type": "mcq",
                "prompt": f"Which approach best validates a solution in {topic_name}?",
                "options_json": [
                    "Checking units, assumptions, and step-by-step logic",
                    "Guessing without checking constraints",
                    "Skipping intermediate reasoning",
                    "Changing definitions mid-problem",
                ],
                "correct_answer": "Checking units, assumptions, and step-by-step logic",
                "hint": "Good scientific reasoning verifies assumptions and consistency.",
                "explanation": "Checking assumptions, logic, and consistency prevents conceptual errors.",
            },
            {
                "question_type": "short_answer",
                "prompt": f"Summarize one key principle or practical application of {topic_name} in {subject_name}.",
                "options_json": [],
                "correct_answer": f"{topic_name} core principle application",
                "hint": "Include a clear cause-and-effect relationship or example.",
                "explanation": f"A strong summary explains how core principles of {topic_name} predict or solve real problems.",
            },
        ]
        while len(questions) < num_questions:
            idx = len(questions) + 1
            questions.append(
                {
                    "question_type": "mcq",
                    "prompt": f"Checkpoint {idx}: When interrupting a lesson on {topic_name} to clarify a term, what happens to the core lesson plan?",
                    "options_json": [
                        "It pauses at the exact step and resumes from there",
                        "It restarts from step 1",
                        "It erases completed steps",
                        "It skips the rest of the topic",
                    ],
                    "correct_answer": "It pauses at the exact step and resumes from there",
                    "hint": "Recall how interruption-aware tutoring preserves lesson continuity.",
                    "explanation": "Interruption-aware tutoring checkpoints the lesson position and resumes accurately.",
                }
            )
        return questions[:num_questions]

    async def evaluate_short_answer(
        self,
        prompt: str,
        correct_answer: str,
        student_answer: str,
        context: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        cleaned = student_answer.strip().lower()
        if not cleaned:
            return {
                "is_correct": False,
                "score_awarded": 0.0,
                "why_wrong": "No answer was entered yet.",
                "hint": "Write a short sentence or number and try again.",
                "feedback": "Please type a short answer so I can check your understanding.",
            }

        p_lower = prompt.lower()
        if "20 n" in p_lower and "4 kg" in p_lower:
            ok = "5" in cleaned
            return {
                "is_correct": ok,
                "score_awarded": 1.0 if ok else 0.0,
                "why_wrong": "" if ok else "The acceleration did not match F_net / m.",
                "hint": "" if ok else "Divide the net force (20 N) by the mass (4 kg).",
                "feedback": "Spot on! Using a = F / m = 20 N / 4 kg = 5 m/s^2."
                if ok
                else "Not quite—remember F = m * a, so a = F / m. Try dividing 20 N by 4 kg!",
            }
        if "shopping cart" in p_lower:
            ok = any(k in cleaned for k in ("loaded", "grocer", "full", "heavy", "heavier", "more mass"))
            return {
                "is_correct": ok,
                "score_awarded": 1.0 if ok else 0.0,
                "why_wrong": "" if ok else "An empty cart has less mass, so it is easier to start or stop.",
                "hint": "" if ok else "Inertia increases with mass—compare which cart has more mass.",
                "feedback": "Exactly right! The loaded cart has greater mass, so it has greater inertia."
                if ok
                else "Not quite—an empty cart is lighter and easier to push. Think about which cart has more mass!",
            }
        if "rolling ball" in p_lower:
            ok = any(k in cleaned for k in ("keep", "forever", "never stop", "constant", "continue", "same speed"))
            return {
                "is_correct": ok,
                "score_awarded": 1.0 if ok else 0.0,
                "why_wrong": "" if ok else "Balls only slow down on Earth because friction and air drag push back.",
                "hint": "" if ok else "With zero friction or air resistance, no unbalanced force acts to slow it.",
                "feedback": "Great intuition! With zero friction, no net force slows it down, so it keeps rolling forever at constant velocity."
                if ok
                else "Close, think again: on Earth friction stops the ball—if friction is zero, what could slow it down?",
            }
        if "swim" in p_lower:
            ok = any(k in cleaned for k in ("water", "reaction", "push", "forward"))
            return {
                "is_correct": ok,
                "score_awarded": 1.0 if ok else 0.0,
                "why_wrong": "" if ok else "The force moving you must act on your body in the forward direction.",
                "hint": "" if ok else "Your hands push water backward—by Newton's 3rd Law, what pushes you forward?",
                "feedback": "Correct! By Newton's Third Law, the water exerts an equal and opposite forward reaction force on your body."
                if ok
                else "Think about action-reaction pairs: your hands push water backward, so what pushes your body forward?",
            }

        if len(cleaned) < 3:
            return {
                "is_correct": False,
                "score_awarded": 0.0,
                "why_wrong": "The answer is too short to show your reasoning.",
                "hint": f"Focus on the core idea: {correct_answer[:120]}",
                "feedback": f"Could you explain in a few words? Hint: focus on {correct_answer[:100]}.",
            }

        expected_tokens = {
            tok
            for tok in re.findall(r"[a-z0-9]+", correct_answer.lower())
            if len(tok) > 3
        }
        student_tokens = set(re.findall(r"[a-z0-9]+", cleaned))
        overlap = expected_tokens.intersection(student_tokens)

        if len(overlap) >= max(1, len(expected_tokens) // 3) or len(cleaned.split()) >= 5:
            is_full = len(overlap) >= max(1, len(expected_tokens) // 2) or "inertia" in cleaned
            score = 1.0 if is_full else 0.7
            return {
                "is_correct": True,
                "score_awarded": score,
                "why_wrong": "",
                "hint": "" if is_full else f"You can also mention: {correct_answer[:120]}",
                "feedback": "Good conceptual explanation!" if is_full else f"Partially complete! Also keep in mind: {correct_answer[:120]}.",
            }

        return {
            "is_correct": False,
            "score_awarded": 0.0,
            "why_wrong": "Your answer missed the key relationship from this step.",
            "hint": f"Re-read the main idea and try mentioning: {', '.join(list(expected_tokens)[:3]) or correct_answer[:80]}.",
            "feedback": f"Not quite on target yet—here's a hint: focus on {', '.join(list(expected_tokens)[:3]) or correct_answer[:80]} and try again!",
        }

    @staticmethod
    def _append_rag_note(text: str, rag_sources: List[Dict[str, Any]]) -> str:
        if not rag_sources:
            return text
        top = rag_sources[0]
        return (
            f"{text}\n\n[Grounded in uploaded material '{top.get('document_name')}' "
            f"(p.{top.get('page_number', 1)})]: {top.get('content', '')[:200].strip()}"
        )
