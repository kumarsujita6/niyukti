"""Abstract base scraper powered by the resilient curl_cffi HTTP client."""

from __future__ import annotations

import hashlib
import html
import logging
import re
import time
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Any
from urllib.parse import urljoin

from scraper.boards.http_client import (
    DEFAULT_BACKOFF_FACTOR,
    DEFAULT_MAX_ATTEMPTS,
    DEFAULT_TIMEOUT,
    ResilientHttpClient,
)

logger = logging.getLogger(__name__)

DATE_FORMATS = (
    "%d %b - %Y",
    "%d %b %Y",
    "%d %B %Y",
    "%b %d %Y",
    "%B %d %Y",
    "%d-%m-%Y",
    "%d.%m.%Y",
    "%d/%m/%Y",
    "%Y-%m-%d",
)


def utc_now_iso() -> str:
    """Return current UTC timestamp formatted as ISO-8601 with Z suffix."""
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def clean_text(value: str | None) -> str:
    """Unescape HTML entities and collapse redundant whitespace."""
    if not value:
        return ""
    unescaped = html.unescape(value)
    return re.sub(r"\s+", " ", unescaped).strip()


def parse_date(value: str | None) -> tuple[str, str]:
    """Parse a portal date string into (YYYY-MM-DD, iso_timestamp_or_empty)."""
    if not value:
        return "", ""
    raw = clean_text(value)
    if not raw:
        return "", ""

    # Handle ISO-8601 timestamps (e.g. 2026-12-18T13:33:03.183Z)
    iso_match = re.match(
        r"^(\d{4}-\d{2}-\d{2})(?:T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?$",
        raw,
    )
    if iso_match:
        date_only = iso_match.group(1)
        try:
            normalized = raw.replace("Z", "+00:00")
            parsed_dt = datetime.fromisoformat(normalized)
            if parsed_dt.tzinfo is None:
                parsed_dt = parsed_dt.replace(tzinfo=timezone.utc)
            iso_full = (
                parsed_dt.astimezone(timezone.utc)
                .replace(microsecond=0)
                .isoformat()
                .replace("+00:00", "Z")
            )
            return date_only, iso_full if "T" in raw else ""
        except ValueError:
            return date_only, ""

    # Normalize punctuation such as "16 Dec - 2026" or "Dec 14, 2026"
    normalized_raw = re.sub(r"\s*,\s*", " ", raw)
    normalized_raw = re.sub(r"\s+", " ", normalized_raw).strip()

    for fmt in DATE_FORMATS:
        try:
            dt = datetime.strptime(normalized_raw, fmt)
            return dt.strftime("%Y-%m-%d"), ""
        except ValueError:
            continue

    # Fallback: extract dd.mm.yyyy / dd-mm-yyyy / dd/mm/yyyy embedded inside strings
    embedded = re.search(r"\b(\d{2})[./-](\d{2})[./-](\d{4})\b", raw)
    if embedded:
        day, month, year = embedded.groups()
        try:
            dt = datetime(int(year), int(month), int(day))
            return dt.strftime("%Y-%m-%d"), ""
        except ValueError:
            pass

    return "", ""


def build_notice_id(
    board: str,
    title: str,
    published_date: str = "",
    unique_url: str = "",
) -> str:
    """Compute a deterministic 16-char hex ID for deduplication."""
    norm_title = re.sub(r"\s+", " ", title.strip().lower())
    payload = f"{board.strip().lower()}::{norm_title}::{published_date.strip()}::{unique_url.strip()}"
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()[:16]


@dataclass
class ScrapeOutcome:
    """Result returned by running a single board scraper safely."""

    board: str
    board_name: str
    region: str
    url: str
    status: str
    healthy: bool
    last_checked: str
    notices: list[dict[str, Any]] = field(default_factory=list)
    duration_ms: int = 0
    ssl_fallback: bool = False
    error: str | None = None


class BaseScraper(ABC):
    """Abstract base scraper providing resilient curl_cffi HTTP requests and SSL fallback."""

    board_id: str = ""
    board_name: str = ""
    region: str = ""
    base_url: str = ""

    def __init__(
        self,
        timeout: float | tuple[float, float] = DEFAULT_TIMEOUT,
        max_retries: int | None = None,
        max_attempts: int = DEFAULT_MAX_ATTEMPTS,
        backoff_factor: float = DEFAULT_BACKOFF_FACTOR,
        http_client: ResilientHttpClient | None = None,
    ) -> None:
        if not self.board_id or not self.base_url:
            raise ValueError("Scraper subclasses must define board_id and base_url.")
        resolved_attempts = (max_retries + 1) if max_retries is not None else max_attempts
        self.timeout = timeout
        self.max_attempts = max(1, resolved_attempts)
        self.backoff_factor = backoff_factor
        self.http_client = http_client or ResilientHttpClient(
            label=self.board_id,
            timeout=self.timeout,
            max_attempts=self.max_attempts,
            backoff_factor=self.backoff_factor,
        )

    @property
    def _ssl_fallback_used(self) -> bool:
        return self.http_client.ssl_fallback_used

    @_ssl_fallback_used.setter
    def _ssl_fallback_used(self, value: bool) -> None:
        self.http_client.ssl_fallback_used = value

    def request(self, method: str, url: str, **kwargs: Any) -> Any:
        """Execute an HTTP request through the resilient HTTP client."""
        return self.http_client.request(method, url, **kwargs)

    def get(self, url: str, **kwargs: Any) -> Any:
        """Perform an HTTP GET request with Chrome impersonation, retry, and SSL fallback."""
        return self.http_client.get(url, **kwargs)

    def resolve_url(self, href: str | None, page_url: str | None = None) -> str:
        """Resolve a relative href to an absolute official URL, ignoring JS pseudo-links."""
        base = page_url or self.base_url
        if not href:
            return base
        stripped = href.strip()
        if not stripped or stripped == "#":
            return base
        lowered = stripped.lower()
        if lowered.startswith(("javascript:", "mailto:", "tel:")):
            return base
        return urljoin(base, stripped)

    def make_notice(
        self,
        title: str,
        url: str | None = None,
        published_date: str = "",
        published_at: str = "",
        source_section: str = "",
        extra: str = "",
    ) -> dict[str, Any]:
        """Build a standardized raw notice dictionary."""
        cleaned_title = clean_text(title)
        resolved_url = (url or "").strip() or self.base_url
        unique_part = resolved_url if resolved_url != self.base_url else ""
        notice_id = build_notice_id(
            board=self.board_id,
            title=cleaned_title,
            published_date=published_date,
            unique_url=unique_part,
        )
        return {
            "id": notice_id,
            "title": cleaned_title,
            "url": resolved_url,
            "board": self.board_id,
            "board_name": self.board_name,
            "region": self.region,
            "published_date": published_date,
            "published_at": published_at,
            "source_section": clean_text(source_section),
            "extra": clean_text(extra),
        }

    @abstractmethod
    def fetch_notices(self) -> list[dict[str, Any]]:
        """Fetch latest raw notices from the board's official portal."""

    def run(self) -> ScrapeOutcome:
        """Execute fetch_notices safely and return health metadata + notices."""
        started = time.monotonic()
        checked_at = utc_now_iso()
        self.http_client.reset_run_state()
        try:
            notices = self.fetch_notices()
            duration_ms = int((time.monotonic() - started) * 1000)
            return ScrapeOutcome(
                board=self.board_id,
                board_name=self.board_name,
                region=self.region,
                url=self.base_url,
                status="ok",
                healthy=True,
                last_checked=checked_at,
                notices=notices,
                duration_ms=duration_ms,
                ssl_fallback=self.http_client.ssl_fallback_used,
                error=None,
            )
        except Exception as exc:
            duration_ms = int((time.monotonic() - started) * 1000)
            logger.exception("[%s] Scrape failed: %s", self.board_id, exc)
            return ScrapeOutcome(
                board=self.board_id,
                board_name=self.board_name,
                region=self.region,
                url=self.base_url,
                status="error",
                healthy=False,
                last_checked=checked_at,
                notices=[],
                duration_ms=duration_ms,
                ssl_fallback=self.http_client.ssl_fallback_used,
                error=f"{type(exc).__name__}: {exc}",
            )
