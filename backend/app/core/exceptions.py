"""Domain and application exceptions."""

from typing import Any, Dict, Optional


class AppError(Exception):
    """Base application exception mapped cleanly to HTTP responses."""

    status_code: int = 400
    error_code: str = "app_error"

    def __init__(
        self,
        message: str,
        status_code: Optional[int] = None,
        error_code: Optional[str] = None,
        details: Optional[Dict[str, Any]] = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        if status_code is not None:
            self.status_code = status_code
        if error_code is not None:
            self.error_code = error_code
        self.details = details or {}


class EntityNotFoundError(AppError):
    status_code = 404
    error_code = "not_found"


class AuthorizationError(AppError):
    status_code = 401
    error_code = "unauthorized"


class ForbiddenError(AppError):
    status_code = 403
    error_code = "forbidden"


class InvalidStateTransitionError(AppError):
    status_code = 409
    error_code = "invalid_state_transition"


class ValidationAppError(AppError):
    status_code = 422
    error_code = "validation_error"


class ExternalProviderError(AppError):
    status_code = 502
    error_code = "external_provider_error"
