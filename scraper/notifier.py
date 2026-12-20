"""Firebase Cloud Messaging (FCM) HTTP v1 topic-condition notifier."""

from __future__ import annotations

import json
import logging
import os
import re
from pathlib import Path
from typing import Any

import requests

logger = logging.getLogger(__name__)

FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
FCM_ENDPOINT_TEMPLATE = "https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
MAX_FCM_TOPICS_IN_CONDITION = 5


def _sanitize_topic_token(value: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_.-]", "_", value.strip().lower())
    return cleaned or "unknown"


def build_topic_condition(notice: dict[str, Any]) -> str:
    """Build an FCM topic boolean condition string for a classified notice.

    Example output:
    'board_ossc' in topics && ('qual_grad' in topics || 'qual_general' in topics) && 'cat_admit' in topics
    """
    board = _sanitize_topic_token(str(notice.get("board", "unknown")))
    category = _sanitize_topic_token(str(notice.get("category", "other")))

    raw_quals = notice.get("qualifications") or [notice.get("qualification") or "general"]
    if isinstance(raw_quals, str):
        raw_quals = [raw_quals]

    specific_quals: list[str] = []
    for item in raw_quals:
        token = _sanitize_topic_token(str(item))
        if token != "general" and token not in specific_quals:
            specific_quals.append(token)

    board_expr = f"'board_{board}' in topics"
    cat_expr = f"'cat_{category}' in topics"

    # FCM supports at most 5 topics per boolean condition expression.
    # Board (1) + category (1) leave room for up to 2 specific quals + qual_general.
    max_specific = MAX_FCM_TOPICS_IN_CONDITION - 3
    if not specific_quals or len(specific_quals) > max_specific:
        qual_expr = "'qual_general' in topics"
    else:
        clauses = [f"'qual_{q}' in topics" for q in specific_quals]
        clauses.append("'qual_general' in topics")
        qual_expr = "(" + " || ".join(clauses) + ")"

    return f"{board_expr} && {qual_expr} && {cat_expr}"


def _format_notification_title(notice: dict[str, Any]) -> str:
    board = str(notice.get("board", "")).upper() or "GOV"
    category_labels = {
        "vacancy": "New Vacancy",
        "admit": "Admit Card",
        "result": "Result",
        "key": "Answer Key",
        "exam_date": "Exam Schedule",
        "other": "Official Notice",
    }
    cat_label = category_labels.get(str(notice.get("category", "other")), "Official Notice")
    return f"[{board}] {cat_label}"


def _load_service_account_info(raw_value: str) -> dict[str, Any]:
    stripped = raw_value.strip()
    if stripped.startswith("{"):
        return json.loads(stripped)
    path = Path(stripped)
    if path.is_file():
        return json.loads(path.read_text(encoding="utf-8"))
    raise ValueError("FIREBASE_SERVICE_ACCOUNT must be a JSON string or an existing JSON file path.")


class FCMNotifier:
    """Send push notifications via FCM HTTP v1 using topic boolean conditions."""

    def __init__(
        self,
        service_account_env: str | None = None,
        timeout: float = 15.0,
    ) -> None:
        raw = service_account_env if service_account_env is not None else os.environ.get("FIREBASE_SERVICE_ACCOUNT", "")
        self._raw_credentials = raw.strip()
        self.timeout = timeout
        self._credentials: Any = None
        self._project_id: str | None = None
        self.enabled = False

        if not self._raw_credentials:
            logger.info("FIREBASE_SERVICE_ACCOUNT env var is not set; skipping FCM notifications.")
            return

        from google.oauth2 import service_account

        info = _load_service_account_info(self._raw_credentials)
        project_id = info.get("project_id")
        if not project_id:
            raise ValueError("FIREBASE_SERVICE_ACCOUNT JSON is missing 'project_id'.")

        self._project_id = str(project_id)
        self._credentials = service_account.Credentials.from_service_account_info(
            info,
            scopes=[FCM_SCOPE],
        )
        self.enabled = True

    def _get_access_token(self) -> str:
        if self._credentials is None:
            raise RuntimeError("FCM credentials are not initialized.")
        if not self._credentials.valid or not self._credentials.token:
            from google.auth.transport.requests import Request

            self._credentials.refresh(Request())
        if not self._credentials.token:
            raise RuntimeError("Failed to obtain OAuth2 access token for FCM.")
        return str(self._credentials.token)

    def build_message(self, notice: dict[str, Any]) -> dict[str, Any]:
        """Construct the FCM HTTP v1 message payload for a notice."""
        condition = build_topic_condition(notice)
        raw_title = str(notice.get("title", "")).strip()
        display_title = str(notice.get("clean_title") or raw_title).strip()
        body_text = display_title if len(display_title) <= 200 else display_title[:197] + "..."
        notice_url = str(notice.get("url", "")).strip()

        payload: dict[str, Any] = {
            "message": {
                "condition": condition,
                "notification": {
                    "title": _format_notification_title(notice),
                    "body": body_text,
                },
                "data": {
                    "id": str(notice.get("id", "")),
                    "board": str(notice.get("board", "")),
                    "region": str(notice.get("region", "")),
                    "qualification": str(notice.get("qualification", "general")),
                    "category": str(notice.get("category", "other")),
                    "title": raw_title,
                    "clean_title": display_title,
                    "notice_type": str(notice.get("notice_type", "")),
                    "ref_number": str(notice.get("ref_number") or ""),
                    "url": notice_url,
                    "published_date": str(notice.get("published_date", "")),
                },
                "android": {"priority": "high"},
            }
        }
        if notice_url:
            payload["message"]["webpush"] = {"fcm_options": {"link": notice_url}}
        return payload

    def send_notice(self, notice: dict[str, Any]) -> dict[str, Any]:
        """Send a single notice notification via FCM HTTP v1."""
        if not self.enabled or not self._project_id:
            return {"status": "skipped", "reason": "missing_credentials"}

        endpoint = FCM_ENDPOINT_TEMPLATE.format(project_id=self._project_id)
        token = self._get_access_token()
        payload = self.build_message(notice)

        response = requests.post(
            endpoint,
            headers={
                "Authorization": f"Bearer {token}",
                "Content-Type": "application/json; charset=utf-8",
            },
            json=payload,
            timeout=self.timeout,
        )
        response.raise_for_status()
        return response.json()

    def notify_many(self, notices: list[dict[str, Any]]) -> dict[str, Any]:
        """Send FCM notifications for a list of newly discovered notices."""
        if not notices:
            return {"sent": 0, "skipped": 0, "failed": 0, "reason": "no_new_notices"}

        if not self.enabled:
            logger.info(
                "Skipping FCM notifications for %d notice(s) because FIREBASE_SERVICE_ACCOUNT is not configured.",
                len(notices),
            )
            return {"sent": 0, "skipped": len(notices), "failed": 0, "reason": "missing_credentials"}

        sent = 0
        failed = 0
        for notice in notices:
            try:
                self.send_notice(notice)
                sent += 1
            except Exception as exc:
                failed += 1
                logger.error("Failed to send FCM notification for notice %s: %s", notice.get("id"), exc)

        return {"sent": sent, "skipped": 0, "failed": failed}
