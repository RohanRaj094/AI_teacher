"""Strict validator and sanitizer for AI-generated whiteboard JSON commands."""

from typing import Any, Dict, List

from pydantic import ValidationError

from app.schemas.whiteboard import AIWhiteboardCommand


def validate_whiteboard_commands(raw_commands: Any) -> List[Dict[str, Any]]:
    """Validate and sanitize AI-generated whiteboard commands; drop unsafe or malformed entries."""
    if not isinstance(raw_commands, list):
        return []

    validated: List[Dict[str, Any]] = []
    for item in raw_commands[:40]:
        if not isinstance(item, dict):
            continue
        try:
            cmd = AIWhiteboardCommand.model_validate(item)
            validated.append(cmd.model_dump(exclude_none=True))
        except ValidationError:
            continue
    return validated
