"""Resilient HTTP client powered by curl_cffi Chrome TLS impersonation."""

from __future__ import annotations

import logging
import ssl
import time
from typing import Any

import requests
import urllib3
from curl_cffi import requests as curl_requests
from curl_cffi.requests import exceptions as curl_exceptions
from requests.adapters import HTTPAdapter

logger = logging.getLogger(__name__)

DEFAULT_IMPERSONATE = "chrome"
DEFAULT_TIMEOUT: float | tuple[float, float] = (12.0, 25.0)
DEFAULT_MAX_ATTEMPTS = 3
DEFAULT_BACKOFF_FACTOR = 1.0
RETRYABLE_STATUS_CODES = frozenset({429, 500, 502, 503, 504})

DEFAULT_HEADERS: dict[str, str] = {
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,application/json;q=0.8,*/*;q=0.7",
    "Accept-Language": "en-IN,en-US;q=0.9,en;q=0.8",
    "Cache-Control": "no-cache",
    "Pragma": "no-cache",
}

FALLBACK_USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/131.0.0.0 Safari/537.36"
)

_SSL_ERROR_MARKERS = (
    "ssl",
    "certificate",
    "cert verify",
    "unable to get local issuer",
    "self-signed",
    "handshake",
    "curl: (35)",
    "curl: (51)",
    "curl: (58)",
    "curl: (59)",
    "curl: (60)",
    "curl: (77)",
    "curl: (83)",
)


class _RelaxedTLSAdapter(HTTPAdapter):
    """Fallback requests adapter permitting legacy TLS ciphers for .gov.in portals."""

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


def is_ssl_error(exc: BaseException) -> bool:
    """Return True if an exception indicates a TLS or certificate verification error."""
    if isinstance(
        exc,
        (
            ssl.SSLError,
            requests.exceptions.SSLError,
            curl_exceptions.CertificateVerifyError,
            curl_exceptions.SSLError,
        ),
    ):
        return True
    cls_name = type(exc).__name__.lower()
    if "ssl" in cls_name or "certificate" in cls_name:
        return True
    message = str(exc).lower()
    return any(marker in message for marker in _SSL_ERROR_MARKERS)


def _parse_retry_after(value: str | None) -> float | None:
    if not value:
        return None
    stripped = value.strip()
    if stripped.isdigit():
        return min(float(int(stripped)), 10.0)
    return None


class ResilientHttpClient:
    """HTTP client using curl_cffi Chrome impersonation, retries, and SSL fallback."""

    def __init__(
        self,
        *,
        label: str = "http",
        impersonate: str = DEFAULT_IMPERSONATE,
        timeout: float | tuple[float, float] = DEFAULT_TIMEOUT,
        max_attempts: int = DEFAULT_MAX_ATTEMPTS,
        backoff_factor: float = DEFAULT_BACKOFF_FACTOR,
        headers: dict[str, str] | None = None,
    ) -> None:
        self.label = label
        self.impersonate = impersonate
        self.timeout = timeout
        self.max_attempts = max(1, max_attempts)
        self.backoff_factor = max(0.0, backoff_factor)
        self.default_headers = dict(DEFAULT_HEADERS)
        if headers:
            self.default_headers.update(headers)

        self.ssl_fallback_used = False
        self._curl_session: curl_requests.Session | None = None
        self._requests_fallback_session: requests.Session | None = None

    def reset_run_state(self) -> None:
        """Reset per-run diagnostics flags such as ssl_fallback_used."""
        self.ssl_fallback_used = False

    def _get_curl_session(self) -> curl_requests.Session:
        if self._curl_session is None:
            self._curl_session = curl_requests.Session(impersonate=self.impersonate)
        return self._curl_session

    def _get_requests_fallback_session(self) -> requests.Session:
        if self._requests_fallback_session is None:
            session = requests.Session()
            session.headers.update(
                {
                    "User-Agent": FALLBACK_USER_AGENT,
                    **self.default_headers,
                }
            )
            session.mount("https://", _RelaxedTLSAdapter())
            session.mount("http://", HTTPAdapter())
            self._requests_fallback_session = session
        return self._requests_fallback_session

    def _merge_headers(self, extra_headers: dict[str, str] | None) -> dict[str, str]:
        merged = dict(self.default_headers)
        if extra_headers:
            merged.update(extra_headers)
        return merged

    def _do_curl_request(
        self,
        method: str,
        url: str,
        *,
        verify: bool,
        headers: dict[str, str],
        kwargs: dict[str, Any],
    ) -> Any:
        session = self._get_curl_session()
        return session.request(
            method,
            url,
            verify=verify,
            headers=headers,
            timeout=kwargs.get("timeout", self.timeout),
            params=kwargs.get("params"),
            data=kwargs.get("data"),
            json=kwargs.get("json"),
            cookies=kwargs.get("cookies"),
            allow_redirects=kwargs.get("allow_redirects", True),
        )

    def _do_requests_relaxed(
        self,
        method: str,
        url: str,
        *,
        headers: dict[str, str],
        kwargs: dict[str, Any],
    ) -> requests.Response:
        urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)
        session = self._get_requests_fallback_session()
        return session.request(
            method,
            url,
            verify=False,
            headers=headers,
            timeout=kwargs.get("timeout", self.timeout),
            params=kwargs.get("params"),
            data=kwargs.get("data"),
            json=kwargs.get("json"),
            cookies=kwargs.get("cookies"),
            allow_redirects=kwargs.get("allow_redirects", True),
        )

    def _try_ssl_fallback(
        self,
        method: str,
        url: str,
        *,
        headers: dict[str, str],
        kwargs: dict[str, Any],
    ) -> Any:
        self.ssl_fallback_used = True
        try:
            resp = self._do_curl_request(
                method,
                url,
                verify=False,
                headers=headers,
                kwargs=kwargs,
            )
            return resp
        except Exception as curl_fallback_err:
            logger.warning(
                "[%s] curl_cffi insecure SSL fallback failed for %s (%s); trying legacy TLS requests fallback.",
                self.label,
                url,
                curl_fallback_err,
            )
            return self._do_requests_relaxed(
                method,
                url,
                headers=headers,
                kwargs=kwargs,
            )

    def request(self, method: str, url: str, **kwargs: Any) -> Any:
        """Send an HTTP request with Chrome impersonation, 3-attempt backoff, and SSL fallback."""
        merged_headers = self._merge_headers(kwargs.get("headers"))
        last_exc: Exception | None = None

        for attempt in range(1, self.max_attempts + 1):
            retry_delay: float | None = None
            try:
                if self.ssl_fallback_used:
                    resp = self._try_ssl_fallback(
                        method,
                        url,
                        headers=merged_headers,
                        kwargs=kwargs,
                    )
                else:
                    resp = self._do_curl_request(
                        method,
                        url,
                        verify=True,
                        headers=merged_headers,
                        kwargs=kwargs,
                    )
            except Exception as exc:
                if is_ssl_error(exc) and not self.ssl_fallback_used:
                    logger.warning(
                        "[%s] SSL verification failed for %s (%s); retrying with SSL fallback.",
                        self.label,
                        url,
                        exc,
                    )
                    try:
                        resp = self._try_ssl_fallback(
                            method,
                            url,
                            headers=merged_headers,
                            kwargs=kwargs,
                        )
                    except Exception as fallback_exc:
                        last_exc = fallback_exc
                        resp = None
                else:
                    last_exc = exc
                    resp = None

            if resp is not None:
                status_code = int(getattr(resp, "status_code", 0) or 0)
                if status_code in RETRYABLE_STATUS_CODES and attempt < self.max_attempts:
                    retry_after = _parse_retry_after(
                        resp.headers.get("Retry-After") if hasattr(resp, "headers") else None
                    )
                    retry_delay = retry_after if retry_after is not None else self.backoff_factor * (2 ** (attempt - 1))
                    last_exc = requests.exceptions.HTTPError(
                        f"HTTP {status_code} for {url}",
                        response=resp,
                    )
                    logger.warning(
                        "[%s] Transient HTTP %d for %s (attempt %d/%d); retrying in %.1fs.",
                        self.label,
                        status_code,
                        url,
                        attempt,
                        self.max_attempts,
                        retry_delay,
                    )
                else:
                    resp.raise_for_status()
                    return resp

            if attempt < self.max_attempts:
                sleep_seconds = retry_delay if retry_delay is not None else self.backoff_factor * (2 ** (attempt - 1))
                if retry_delay is None:
                    logger.warning(
                        "[%s] Request failed (%s %s, attempt %d/%d): %s; retrying in %.1fs.",
                        self.label,
                        method,
                        url,
                        attempt,
                        self.max_attempts,
                        last_exc,
                        sleep_seconds,
                    )
                if sleep_seconds > 0:
                    time.sleep(sleep_seconds)

        assert last_exc is not None
        raise last_exc

    def get(self, url: str, **kwargs: Any) -> Any:
        """Perform a resilient HTTP GET request."""
        return self.request("GET", url, **kwargs)

    def close(self) -> None:
        """Close underlying HTTP sessions if initialized."""
        if self._curl_session is not None:
            try:
                self._curl_session.close()
            except Exception:
                pass
            self._curl_session = None
        if self._requests_fallback_session is not None:
            try:
                self._requests_fallback_session.close()
            except Exception:
                pass
            self._requests_fallback_session = None
