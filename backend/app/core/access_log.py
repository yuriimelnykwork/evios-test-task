"""
Structured security / observability logging (denied auth attempts).

Log lines are single JSON objects on the app.security logger so they are easy
to grep or ship to Loki / ELK / CloudWatch without extra dependencies.
"""

from __future__ import annotations

import json
import logging
from typing import Any

from app.models import User, UserRole

logger = logging.getLogger("app.security")


def _dump(event: str, payload: dict[str, Any]) -> None:
    line = json.dumps({"event": event, **payload}, ensure_ascii=False)
    logger.info(line)


def log_authorization_denied(
    *,
    user: User | None,
    path: str,
    method: str,
    reason: str,
    detail: str,
    resource: str | None = None,
    required_roles: list[str] | None = None,
) -> None:
    """Log a 403-style authorization failure (user is usually known)."""
    payload: dict[str, Any] = {
        "path": path,
        "method": method,
        "reason": reason,
        "detail": detail,
    }
    if user is not None:
        payload["user_id"] = str(user.id)
        role = user.role
        payload["user_role"] = role.value if isinstance(role, UserRole) else str(role)
    else:
        payload["user_id"] = None
        payload["user_role"] = None
    if resource is not None:
        payload["resource"] = resource
    if required_roles is not None:
        payload["required_roles"] = required_roles
    _dump("authorization_denied", payload)


def log_authentication_failed(
    *,
    path: str,
    method: str,
    detail: str,
) -> None:
    """Log invalid/expired token or other auth-layer failure (no user context)."""
    _dump(
        "authentication_failed",
        {"path": path, "method": method, "detail": detail},
    )
