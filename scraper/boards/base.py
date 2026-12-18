"""Abstract base scraper with retries, timeouts, and SSL fallback handling."""

from __future__ import annotations

import hashlib
import html
import logging
import re
import ssl
import time
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Any
from urllib.parse import urljoin

import requests
import urllib3
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

logger = logging.getLogger(__name__)

DEFAULT_USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/125.0.0.0 Safari/537.36"
)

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


class RelaxedTLSAdapter(HTTPAdapter):
    """HTTPAdapter with relaxed SSL verification and legacy TLS cipher fallback."""

    def init_poolmanager(self, *args: Any, **kwargs: Any) -> None:
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        try:
            ctx.set_ciphers("DEFAULT:@SECLEVEL=1")
        except ssl.SSLError:
            pass
        if hasattr(ssl, "OP_LEGACY_SERVER_CONNECT"):
            ctx.options |= ssl.OP_LEGACY_SERVER_CONNECT
        kwargs["ssl_context"] = ctx
        super().init_poolmanager(*args, **kwargs)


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
    """Abstract base scraper providing resilient HTTP requests and SSL fallback."""

    board_id: str = ""
    board_name: str = ""
    region: str = ""
    base_url: str = ""

    def __init__(
        self,
        timeout: float | tuple[float, float] = (10.0, 20.0),
        max_retries: int = 3,
        backoff_factor: float = 1.0,
    ) -> None:
        if not self.board_id or not self.base_url:
            raise ValueError("Scraper subclasses must define board_id and base_url.")
        self.timeout = timeout
        self.max_retries = max_retries
        self.backoff_factor = backoff_factor
        self._ssl_fallback_used = False
        self._strict_session = self._build_session(relaxed_tls=False)
        self._fallback_session: requests.Session | None = None

    def _build_session(self, relaxed_tls: bool = False) -> requests.Session:
        session = requests.Session()
        session.headers.update(
            {
                "User-Agent": DEFAULT_USER_AGENT,
                "Accept": "text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8",
                "Accept-Language": "en-IN,en-US;q=0.9,en;q=0.8",
                "Connection": "keep-alive",
            }
        )
        retry_cfg = Retry(
            total=None,
            connect=0,
            read=0,
            other=0,
            status=self.max_retries,
            backoff_factor=self.backoff_factor,
            status_forcelist=(429, 500, 502, 503, 504),
            allowed_methods=frozenset({"GET", "HEAD", "OPTIONS"}),
            respect_retry_after_header=True,
            raise_on_status=False,
        )
        adapter = RelaxedTLSAdapter(max_retries=retry_cfg) if relaxed_tls else HTTPAdapter(max_retries=retry_cfg)
        session.mount("https://", adapter)
        session.mount("http://", HTTPAdapter(max_retries=retry_cfg))
        return session

    def _get_fallback_session(self) -> requests.Session:
        if self._fallback_session is None:
            self._fallback_session = self._build_session(relaxed_tls=True)
        return self._fallback_session

    def request(
        self,
        method: str,
        url: str,
        **kwargs: Any,
    ) -> requests.Response:
        """Execute an HTTP request with timeouts, retries, and SSL verification fallback."""
        kwargs.setdefault("timeout", self.timeout)
        last_exc: Exception | None = None

        for attempt in range(self.max_retries + 1):
            try:
                if self._ssl_fallback_used:
                    resp = self._request_relaxed(method, url, **kwargs)
                else:
                    resp = self._strict_session.request(method, url, **kwargs)
                resp.raise_for_status()
                return resp
            except requests.exceptions.SSLError as ssl_err:
                last_exc = ssl_err
                if not self._ssl_fallback_used:
                    logger.warning(
                        "[%s] SSL verification failed for %s (%s); retrying with relaxed SSL fallback.",
                        self.board_id,
                        url,
                        ssl_err,
                    )
                    self._ssl_fallback_used = True
                    try:
                        resp = self._request_relaxed(method, url, **kwargs)
                        resp.raise_for_status()
                        return resp
                    except requests.exceptions.RequestException as fallback_err:
                        last_exc = fallback_err
            except requests.exceptions.RequestException as req_err:
                last_exc = req_err

            if attempt < self.max_retries:
                sleep_seconds = self.backoff_factor * (2**attempt)
                logger.warning(
                    "[%s] Request failed (%s %s, attempt %d/%d): %s; retrying in %.1fs.",
                    self.board_id,
                    method,
                    url,
                    attempt + 1,
                    self.max_retries + 1,
                    last_exc,
                    sleep_seconds,
                )
                time.sleep(sleep_seconds)

        assert last_exc is not None
        raise last_exc

    def _request_relaxed(self, method: str, url: str, **kwargs: Any) -> requests.Response:
        urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)
        session = self._get_fallback_session()
        req_kwargs = dict(kwargs)
        req_kwargs["verify"] = False
        return session.request(method, url, **req_kwargs)

    def get(self, url: str, **kwargs: Any) -> requests.Response:
        """Perform an HTTP GET request with retry and SSL fallback support."""
        return self.request("GET", url, **kwargs)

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
        self._ssl_fallback_used = False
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
                ssl_fallback=self._ssl_fallback_used,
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
                ssl_fallback=self._ssl_fallback_used,
                error=f"{type(exc).__name__}: {exc}",
            )
