"""Staff Selection Commission (SSC) notice scraper for ssc.gov.in."""

from __future__ import annotations

import logging
from typing import Any
from urllib.parse import quote

from scraper.boards.base import BaseScraper, clean_text, parse_date

logger = logging.getLogger(__name__)


class SSCScraper(BaseScraper):
    """Fetch latest recruitment notices, results, keys, and admit cards from ssc.gov.in."""

    board_id = "ssc"
    board_name = "Staff Selection Commission (SSC)"
    region = "central"
    base_url = "https://ssc.gov.in/home/notice-board"

    api_url = "https://ssc.gov.in/api/general-website/portal/records"
    attachment_base_url = "https://ssc.gov.in/api/attachment/"
    content_sections: tuple[tuple[str, int], ...] = (
        ("notice-boards", 30),
        ("results", 15),
        ("answer-key", 10),
        ("admit-card", 10),
    )

    def _extract_attachment_url(self, item: dict[str, Any]) -> str:
        attachments = item.get("attachments") or []
        if isinstance(attachments, list) and attachments:
            # Prefer non-writeup official documents (e.g., actual result list) when multiple exist.
            preferred = next(
                (
                    att
                    for att in attachments
                    if isinstance(att, dict)
                    and att.get("path")
                    and str(att.get("documentType") or "").lower() != "writeup"
                ),
                None,
            )
            chosen = preferred or next(
                (att for att in attachments if isinstance(att, dict) and att.get("path")),
                None,
            )
            if chosen and chosen.get("path"):
                norm_path = str(chosen["path"]).replace("\\", "/").lstrip("/")
                encoded = quote(norm_path, safe="/")
                return f"{self.attachment_base_url}{encoded}"

        redirect_url = str(item.get("redirectUrl") or "").strip()
        if redirect_url:
            return self.resolve_url(redirect_url, "https://ssc.gov.in/")

        return self.base_url

    def _fetch_section(self, content_type: str, limit: int) -> list[dict[str, Any]]:
        params = {
            "page": 1,
            "limit": limit,
            "contentType": content_type,
            "key": "createdAt",
            "order": "DESC",
            "isAttachment": "true",
            "language": "english",
            "attributes": (
                "id,headline,examId,contentType,redirectUrl,"
                "startDate,endDate,language,createdAt"
            ),
        }
        response = self.get(
            self.api_url,
            params=params,
            headers={
                "Accept": "application/json, text/plain, */*",
                "Origin": "https://ssc.gov.in",
                "Referer": "https://ssc.gov.in/home/notice-board",
            },
        )
        payload = response.json()
        if str(payload.get("statusCode", "")) != "200":
            raise ValueError(
                f"Unexpected SSC API statusCode={payload.get('statusCode')}: "
                f"{payload.get('error') or payload.get('statusMessage')}"
            )

        records = payload.get("data") or []
        parsed: list[dict[str, Any]] = []
        for item in records:
            if not isinstance(item, dict):
                continue
            title = clean_text(item.get("headline"))
            if not title:
                continue
            date_only, iso_ts = parse_date(item.get("createdAt") or item.get("startDate"))
            notice_url = self._extract_attachment_url(item)
            parsed.append(
                self.make_notice(
                    title=title,
                    url=notice_url,
                    published_date=date_only,
                    published_at=iso_ts,
                    source_section=str(item.get("contentType") or content_type),
                )
            )
        return parsed

    def fetch_notices(self) -> list[dict[str, Any]]:
        """Fetch and deduplicate notices across SSC portal content sections."""
        notices_by_id: dict[str, dict[str, Any]] = {}
        failures = 0
        last_error: Exception | None = None

        for content_type, limit in self.content_sections:
            try:
                section_items = self._fetch_section(content_type, limit)
                for notice in section_items:
                    notices_by_id.setdefault(notice["id"], notice)
            except Exception as exc:
                failures += 1
                last_error = exc
                logger.warning("[ssc] Failed fetching section '%s': %s", content_type, exc)

        if failures == len(self.content_sections) and last_error is not None:
            raise last_error

        if not notices_by_id:
            raise ValueError("No notices returned from SSC API.")

        return list(notices_by_id.values())
