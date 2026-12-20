"""Unit tests for v2.0.0 structured notice parsing, HTTP resilience, and merge-without-wipe."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from curl_cffi.requests import exceptions as curl_exceptions

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scraper.boards.base import BaseScraper
from scraper.boards.http_client import ResilientHttpClient, is_ssl_error
from scraper.classifier import (
    VALID_NOTICE_TYPES,
    classify_notice,
    clean_notice_title,
    extract_deadline_date,
    extract_ref_number,
)
from scraper.main import run_pipeline
from scraper.notifier import FCMNotifier


class _StubScraper(BaseScraper):
    def __init__(self, board_id: str, board_name: str, region: str, base_url: str, items=None, exc=None):
        self.board_id = board_id
        self.board_name = board_name
        self.region = region
        self.base_url = base_url
        super().__init__(max_attempts=1, backoff_factor=0.0)
        self._items = items or []
        self._exc = exc

    def fetch_notices(self):
        if self._exc is not None:
            raise self._exc
        return self._items


class StructuredParsingTests(unittest.TestCase):
    def test_osssc_corrigendum_parsing(self):
        raw = (
            "Corrigendum No. IIE-125/2026-3870/OSSSC dated - 14.12.2026 - "
            "Conduct of Practical Skill Test in Basic Computer Skills for the posts of "
            "RI, ICDS Supervisor, VAW, Junior Assistant, ARI, Amin & SFS under CRE-2025"
        )
        result = classify_notice(raw, board="osssc")
        self.assertEqual(
            result["clean_title"],
            "Conduct of Practical Skill Test in Basic Computer Skills for the posts of "
            "RI, ICDS Supervisor, VAW, Junior Assistant, ARI, Amin & SFS under CRE-2025",
        )
        self.assertEqual(result["ref_number"], "IIE-125/2026-3870/OSSSC")
        self.assertEqual(result["notice_type"], "Corrigendum")
        self.assertTrue(result["is_corrigendum"])
        self.assertIsNone(result["deadline_date"])
        # Category stays exam_date for backward-compatible FCM topics.
        self.assertEqual(result["category"], "exam_date")

    def test_osssc_extension_and_all_caps_normalization(self):
        raw = (
            "Notification No. IIE-99/2026-3863/OSSSC dated - 14.12.2026 - "
            "EXTENSION OF DATELINE FOR REGISTRATION / RE-REGISTRATION / "
            "SUBMISSION OF ONLINE APPLICATIONS FOR THE POST OF MEDICAL LABORATORY TECHNICIAN-2026."
        )
        result = classify_notice(raw, board="osssc")
        self.assertEqual(result["ref_number"], "IIE-99/2026-3863/OSSSC")
        self.assertEqual(result["notice_type"], "Extension")
        self.assertTrue(result["is_corrigendum"])
        self.assertEqual(
            result["clean_title"],
            "Extension of Dateline for Registration / Re-Registration / "
            "Submission of Online Applications for the Post of Medical Laboratory Technician-2026",
        )
        self.assertFalse(result["clean_title"].isupper())

    def test_opsc_and_ossc_ref_number_and_clean_title(self):
        opsc_raw = "Assistant Horticulture Officer (Advt. No. 06 of 2026-27) - Document Verification and Interview Notice"
        opsc_res = classify_notice(opsc_raw, board="opsc")
        self.assertEqual(opsc_res["ref_number"], "06 of 2026-27")
        self.assertEqual(
            opsc_res["clean_title"],
            "Assistant Horticulture Officer - Document Verification and Interview Notice",
        )
        self.assertEqual(opsc_res["notice_type"], "Exam Date")
        self.assertFalse(opsc_res["is_corrigendum"])

        ossc_raw = (
            "Mock test link for Preliminary Examination of Combined Graduate Level "
            "Recruitment Examination for Gr-B & Gr-C Specialist Posts/Services-2025 "
            "Advt No.5919/OSSC Dated:30.12.2025."
        )
        ossc_res = classify_notice(ossc_raw, board="ossc")
        self.assertEqual(ossc_res["ref_number"], "5919/OSSC")
        self.assertNotIn("Advt No.5919/OSSC", ossc_res["clean_title"])
        self.assertEqual(ossc_res["notice_type"], "Notice")
        self.assertIsNone(ossc_res["deadline_date"])

    def test_ssc_mixed_all_caps_and_acronyms(self):
        raw = (
            "Multi Tasking (Non-Technical) Staff, and Havaldar (CBIC and CBN) Examination, 2025 : "
            "List-VI- List of DEPARTMENT ALLOCATION OF QUALIFIED CANDIDATES "
            "(IN ROLL NO. ORDER) (FOR THE POST OF MULTI TASKING (NON-TECHNICAL) STAFF)"
        )
        cleaned = clean_notice_title(raw)
        self.assertIn("(CBIC and CBN)", cleaned)
        self.assertIn("Roll No. Order", cleaned)
        self.assertNotIn("QUALIFIED CANDIDATES", cleaned)

        with_held_raw = (
            "Sub-Inspector in Delhi Police and Central Armed Police Forces Examination, 2025: "
            "LIST OF WITH-HELD CANDIDATES ( LIST-3 )"
        )
        self.assertIn("With-Held Candidates (List-3)", clean_notice_title(with_held_raw))

    def test_all_notice_types(self):
        cases = [
            ("Corrigendum No. 12/2026 - Revised syllabus for JE Exam", "Corrigendum", True),
            ("Addendum to Advt. No. 05 of 2026-27 regarding vacancies", "Corrigendum", True),
            ("Extension of last date for online application submission", "Extension", True),
            ("Download Admit Card for CGL Tier-I Examination 2026", "Admit Card", False),
            ("Declaration of Final Result of Combined Graduate Level Exam", "Result", False),
            ("Uploading of Tentative Answer Keys along with Response Sheet", "Answer Key", False),
            ("Schedule of Computer Based Examination 2026", "Exam Date", False),
            ("Detailed Advertisement for Direct Recruitment of Staff Nurse", "Vacancy", False),
            ("Tender Notice - Supply of Office Printers", "Notice", False),
        ]
        for title, expected_type, expected_corr in cases:
            with self.subTest(title=title):
                self.assertIn(expected_type, VALID_NOTICE_TYPES)
                res = classify_notice(title, board="ssc")
                self.assertEqual(res["notice_type"], expected_type)
                self.assertEqual(res["is_corrigendum"], expected_corr)

    def test_deadline_date_extraction(self):
        self.assertEqual(
            extract_deadline_date("Tender Notice - Link shall be available till 22.12.2026"),
            "2026-12-22",
        )
        self.assertEqual(
            extract_deadline_date(
                "Notification No. IIE-99/2026-3863/OSSSC dated - 14.12.2026 - "
                "Extension of last date for online application extended up to 31.12.2026"
            ),
            "2026-12-31",
        )
        self.assertEqual(
            extract_deadline_date("Closing date for submission of forms is 15 Jan 2027."),
            "2027-01-15",
        )
        self.assertEqual(
            extract_deadline_date("Written examination will be held on 20-02-2027 across Odisha"),
            "2027-02-20",
        )
        self.assertEqual(
            extract_deadline_date("Interview scheduled on February 5, 2027 at Cuttack"),
            "2027-02-05",
        )
        # Issuance date in prefix, trailing Advt dated, and unrelated event dates must be ignored.
        self.assertIsNone(
            extract_deadline_date(
                "Notification No. IIE-111/2026-3796/OSSSC dated - 11.12.2026 - "
                "Publication of Provisional Additional List"
            )
        )
        self.assertIsNone(
            extract_deadline_date(
                "Assistant Executive Engineer (Advt. No. 13 of 2026-27) - Notice relating to Odisha Bandh on 09.12.2026"
            )
        )
        self.assertIsNone(
            extract_deadline_date(
                "Mock test link for Preliminary Exam Advt No.5919/OSSC Dated:30.12.2025."
            )
        )

    def test_extract_ref_number_absent(self):
        self.assertIsNone(extract_ref_number("Multi Tasking Staff Examination Result 2025"))


class ResilientHttpClientTests(unittest.TestCase):
    def test_is_ssl_error_detection(self):
        self.assertTrue(is_ssl_error(curl_exceptions.CertificateVerifyError("cert failed")))
        self.assertTrue(is_ssl_error(curl_exceptions.SSLError("SSL handshake error")))
        self.assertTrue(is_ssl_error(RuntimeError("curl: (60) SSL certificate problem")))
        self.assertFalse(is_ssl_error(TimeoutError("connect timed out")))

    def test_retries_three_attempts_with_exponential_backoff(self):
        client = ResilientHttpClient(label="ssc", max_attempts=3, backoff_factor=0.5)
        with patch.object(
            client,
            "_do_curl_request",
            side_effect=curl_exceptions.CurlError("connection timed out"),
        ) as mock_req, patch("scraper.boards.http_client.time.sleep") as mock_sleep:
            with self.assertRaises(curl_exceptions.CurlError):
                client.get("https://ssc.gov.in/")

        self.assertEqual(mock_req.call_count, 3)
        self.assertEqual([c.args[0] for c in mock_sleep.call_args_list], [0.5, 1.0])

    def test_retries_transient_503_then_succeeds(self):
        client = ResilientHttpClient(label="opsc", max_attempts=3, backoff_factor=0.2)
        resp_503 = MagicMock(status_code=503, headers={})
        resp_200 = MagicMock(status_code=200, headers={})
        resp_200.raise_for_status.return_value = None

        with patch.object(
            client,
            "_do_curl_request",
            side_effect=[resp_503, resp_200],
        ) as mock_req, patch("scraper.boards.http_client.time.sleep") as mock_sleep:
            resp = client.get("https://www.opsc.gov.in/Public/OPSC/Default.aspx")

        self.assertIs(resp, resp_200)
        self.assertEqual(mock_req.call_count, 2)
        mock_sleep.assert_called_once_with(0.2)

    def test_curl_ssl_fallback_then_requests_legacy_fallback(self):
        client = ResilientHttpClient(label="osssc", max_attempts=2, backoff_factor=0.0)
        ok_resp = MagicMock(status_code=200, headers={})
        ok_resp.raise_for_status.return_value = None

        with patch.object(
            client,
            "_do_curl_request",
            side_effect=[
                curl_exceptions.CertificateVerifyError("bad cert"),
                curl_exceptions.SSLError("legacy cipher unsupported"),
            ],
        ), patch.object(
            client,
            "_do_requests_relaxed",
            return_value=ok_resp,
        ) as mock_legacy:
            resp = client.get("https://www.osssc.gov.in/Public/OSSSC/Default.aspx")

        self.assertIs(resp, ok_resp)
        self.assertTrue(client.ssl_fallback_used)
        mock_legacy.assert_called_once()


class MergeWithoutWipeTests(unittest.TestCase):
    def test_failed_board_preserves_cached_notices_and_backfills_v2_fields(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir = Path(tmp)
            # Pre-seed a v1 notices.json (no clean_title / ref_number / notice_type fields).
            legacy_notices = {
                "version": 1,
                "updated_at": "2026-12-18T12:00:00Z",
                "total": 2,
                "max_notices": 300,
                "notices": [
                    {
                        "id": "ssc_legacy_1",
                        "title": "Combined Graduate Level Examination 2025: LIST OF SELECTED CANDIDATES",
                        "url": "https://ssc.gov.in/api/attachment/cgl.pdf",
                        "region": "central",
                        "board": "ssc",
                        "board_name": "Staff Selection Commission (SSC)",
                        "qualification": "grad",
                        "qualifications": ["grad"],
                        "category": "result",
                        "published_date": "2026-12-18",
                        "published_at": "2026-12-18T10:00:00Z",
                        "scraped_at": "2026-12-18T11:00:00Z",
                        "source_section": "results",
                        "extra": "",
                    },
                    {
                        "id": "opsc_legacy_1",
                        "title": "Assistant Section Officer (Advt. No. 15 of 2026-27) - Scribe Notice",
                        "url": "https://www.opsc.gov.in/Public/OPSC/Default.aspx",
                        "region": "odisha",
                        "board": "opsc",
                        "board_name": "Odisha Public Service Commission (OPSC)",
                        "qualification": "grad",
                        "qualifications": ["grad"],
                        "category": "other",
                        "published_date": "2026-12-17",
                        "published_at": "",
                        "scraped_at": "2026-12-18T11:00:00Z",
                        "source_section": "whats_new",
                        "extra": "",
                    },
                ],
            }
            (data_dir / "notices.json").write_text(json.dumps(legacy_notices), encoding="utf-8")

            legacy_status = {
                "version": 1,
                "boards": {
                    "ssc": {"last_success": "2026-12-18T11:00:00Z"},
                    "opsc": {"last_success": "2026-12-18T11:00:00Z"},
                },
            }
            (data_dir / "status.json").write_text(json.dumps(legacy_status), encoding="utf-8")

            # SSC fails hard, OPSC returns empty error, OSSC succeeds with 1 new notice.
            ssc_fail = _StubScraper(
                "ssc",
                "Staff Selection Commission (SSC)",
                "central",
                "https://ssc.gov.in/home/notice-board",
                exc=curl_exceptions.CurlError("Operation timed out after 25000 ms"),
            )
            opsc_fail = _StubScraper(
                "opsc",
                "Odisha Public Service Commission (OPSC)",
                "odisha",
                "https://www.opsc.gov.in/Public/OPSC/Default.aspx",
                exc=RuntimeError("Portal maintenance 503"),
            )
            ossc_ok = _StubScraper(
                "ossc",
                "Odisha Staff Selection Commission (OSSC)",
                "odisha",
                "https://www.ossc.gov.in/Public/OSSC/Default.aspx",
                items=[
                    {
                        "id": "ossc_new_1",
                        "title": "Download Admit Card for CGLRE 2026",
                        "url": "https://www.ossc.gov.in/Public/OSSC/admit.pdf",
                        "board": "ossc",
                        "board_name": "Odisha Staff Selection Commission (OSSC)",
                        "region": "odisha",
                        "published_date": "2026-12-20",
                        "published_at": "",
                        "source_section": "whats_new",
                        "extra": "",
                    }
                ],
            )

            result = run_pipeline(
                data_dir=data_dir,
                scrapers=[ssc_fail, opsc_fail, ossc_ok],
                notifier=FCMNotifier(service_account_env=""),
            )

            saved_notices = json.loads((data_dir / "notices.json").read_text(encoding="utf-8"))["notices"]
            by_id = {n["id"]: n for n in saved_notices}

            # Neither SSC nor OPSC cached notices were wiped!
            self.assertEqual(set(by_id.keys()), {"ssc_legacy_1", "opsc_legacy_1", "ossc_new_1"})
            self.assertEqual(by_id["ssc_legacy_1"]["scraped_at"], "2026-12-18T11:00:00Z")
            self.assertEqual(by_id["ssc_legacy_1"]["notice_type"], "Result")
            self.assertEqual(by_id["opsc_legacy_1"]["ref_number"], "15 of 2026-27")
            self.assertEqual(by_id["opsc_legacy_1"]["clean_title"], "Assistant Section Officer - Scribe Notice")
            self.assertEqual(by_id["ossc_new_1"]["notice_type"], "Admit Card")

            saved_status = json.loads((data_dir / "status.json").read_text(encoding="utf-8"))
            self.assertEqual(saved_status["overall_status"], "degraded")
            self.assertEqual(result["status"]["new_notices_found"], 1)
            self.assertFalse(saved_status["boards"]["ssc"]["healthy"])
            self.assertIn("Operation timed out", saved_status["boards"]["ssc"]["error"])
            self.assertEqual(saved_status["boards"]["ssc"]["last_success"], "2026-12-18T11:00:00Z")
            self.assertIsNotNone(saved_status["boards"]["ssc"]["last_error_at"])
            self.assertFalse(saved_status["boards"]["opsc"]["healthy"])
            self.assertIn("Portal maintenance 503", saved_status["boards"]["opsc"]["error"])


if __name__ == "__main__":
    unittest.main()
