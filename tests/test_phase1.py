"""Unit tests for Phase 1 of the Government Job Notification Tracker."""

from __future__ import annotations

import json
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

import requests

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scraper.boards.base import BaseScraper, parse_date
from scraper.boards.central.ssc import SSCScraper
from scraper.boards.odisha.opsc import OPSCScraper
from scraper.boards.odisha.ossc import OSSCScraper
from scraper.boards.odisha.osssc import OSSSCScraper
from scraper.classifier import classify_notice
from scraper.main import MAX_NOTICES, run_pipeline
from scraper.notifier import FCMNotifier, build_topic_condition


class _DummyScraper(BaseScraper):
    board_id = "dummy"
    board_name = "Dummy Board"
    region = "central"
    base_url = "https://example.gov.in/notices"

    def __init__(self, items=None, exc=None, **kwargs):
        super().__init__(**kwargs)
        self._items = items or []
        self._exc = exc

    def fetch_notices(self):
        if self._exc is not None:
            raise self._exc
        return self._items


class ClassifierTests(unittest.TestCase):
    def test_qualification_rules_and_false_positive_guards(self):
        cases = [
            ("Multi Tasking (Non-Technical) Staff, and Havaldar Examination, 2025", "ssc", "10th"),
            ("Constable (GD) in Central Armed Police Forces (CAPFs) Examination", "ssc", "10th"),
            ("Combined Higher Secondary (10+2) Level Examination, 2025", "ssc", "12th"),
            ("Junior Secretariat Assistant/ Lower Division Clerk Grade Examination", "ssc", "12th"),
            ("Combined Graduate Level Recruitment Examination (CGLRE)-2025", "ossc", "grad"),
            ("Sub Inspector in Delhi Police & CAPFs Examination 2026", "ssc", "grad"),
            ("Combined Hindi Translators Examination, 2026", "ssc", "pg"),
            ("Assistant Executive Engineer (Civil & Mechanical) Notice", "opsc", "tech"),
            ("Notification for the post of Nursing Officer-2026", "osssc", "tech"),
            ("Tender Notice - Link shall be available till 22.12.2026", "opsc", "general"),
        ]
        for title, board, expected_qual in cases:
            with self.subTest(title=title):
                result = classify_notice(title=title, board=board)
                self.assertEqual(result["qualification"], expected_qual)

    def test_category_rules_and_precedence(self):
        cases = [
            ("Download the Admission Letter for Preliminary Examination of CGLRE", "ossc", "admit"),
            ("Release of Intimation Letters for Nursing Officer-2026", "osssc", "admit"),
            ("Assistant Public Prosecutor - Objection / Suggestion to Questions / Answers Invitation Notice", "opsc", "key"),
            ("Uploading of Tentative Answer Keys along with Response Sheet(s)", "ssc", "key"),
            ("List of 1578 Candidates Provisionally recommended under Combined Graduate Level Recruitment Examination", "ossc", "result"),
            ("Assistant Horticulture Officer (Advt. No. 06 of 2026-27) - Document Verification and Interview Notice", "opsc", "exam_date"),
            ("Detail Notice regarding the programme of Preliminary Examination", "ossc", "exam_date"),
            ("Detailed Advertisement for Combined Higher Secondary (10+2) Level Examination", "ossc", "vacancy"),
            ("EXTENSION OF DATELINE FOR SUBMISSION OF ONLINE APPLICATIONS FOR MEDICAL LAB TECHNICIAN", "osssc", "vacancy"),
            ("Assistant Section Officer (Advt. No. 15 of 2026-27) - Scribe Notice", "opsc", "other"),
            ("Tender Notice - Supply of MS Windows Server 2025 Software Licenses", "opsc", "other"),
        ]
        for title, board, expected_cat in cases:
            with self.subTest(title=title):
                result = classify_notice(title=title, board=board)
                self.assertEqual(result["category"], expected_cat)

    def test_region_assignment(self):
        self.assertEqual(classify_notice("Notice", "ssc")["region"], "central")
        self.assertEqual(classify_notice("Notice", "opsc")["region"], "odisha")
        self.assertEqual(classify_notice("Notice", "ossc")["region"], "odisha")
        self.assertEqual(classify_notice("Notice", "osssc")["region"], "odisha")


class NotifierTests(unittest.TestCase):
    def test_build_topic_condition_matches_prompt_format(self):
        cond = build_topic_condition(
            {"board": "ossc", "qualification": "grad", "category": "admit"}
        )
        self.assertEqual(
            cond,
            "'board_ossc' in topics && ('qual_grad' in topics || 'qual_general' in topics) && 'cat_admit' in topics",
        )

    def test_build_topic_condition_general_and_multi_qual(self):
        cond_general = build_topic_condition(
            {"board": "ssc", "qualification": "general", "category": "other"}
        )
        self.assertEqual(
            cond_general,
            "'board_ssc' in topics && 'qual_general' in topics && 'cat_other' in topics",
        )

        cond_multi = build_topic_condition(
            {
                "board": "osssc",
                "qualification": "12th",
                "qualifications": ["12th", "10th"],
                "category": "vacancy",
            }
        )
        self.assertEqual(
            cond_multi,
            "'board_osssc' in topics && ('qual_12th' in topics || 'qual_10th' in topics || 'qual_general' in topics) && 'cat_vacancy' in topics",
        )

    def test_graceful_skip_when_env_var_missing(self):
        with patch.dict("os.environ", {"FIREBASE_SERVICE_ACCOUNT": ""}, clear=False):
            notifier = FCMNotifier()
            self.assertFalse(notifier.enabled)
            summary = notifier.notify_many(
                [{"id": "1", "board": "ssc", "qualification": "grad", "category": "result", "title": "Test"}]
            )
            self.assertEqual(summary["sent"], 0)
            self.assertEqual(summary["skipped"], 1)
            self.assertEqual(summary["reason"], "missing_credentials")

    def test_send_notice_calls_fcm_v1_endpoint(self):
        fake_sa = json.dumps(
            {
                "type": "service_account",
                "project_id": "niyukti-test",
                "private_key_id": "key1",
                "private_key": "-----BEGIN PRIVATE KEY-----\nFAKE\n-----END PRIVATE KEY-----\n",
                "client_email": "test@niyukti-test.iam.gserviceaccount.com",
                "token_uri": "https://oauth2.googleapis.com/token",
            }
        )
        mock_creds = MagicMock()
        mock_creds.valid = True
        mock_creds.token = "fake-oauth-token"

        mock_resp = MagicMock()
        mock_resp.json.return_value = {"name": "projects/niyukti-test/messages/123"}
        mock_resp.raise_for_status.return_value = None

        google_mod = types.ModuleType("google")
        oauth2_mod = types.ModuleType("google.oauth2")
        service_account_mod = types.ModuleType("google.oauth2.service_account")
        service_account_mod.Credentials = MagicMock()
        service_account_mod.Credentials.from_service_account_info.return_value = mock_creds
        auth_mod = types.ModuleType("google.auth")
        transport_mod = types.ModuleType("google.auth.transport")
        requests_mod = types.ModuleType("google.auth.transport.requests")
        requests_mod.Request = MagicMock()

        fake_modules = {
            "google": google_mod,
            "google.oauth2": oauth2_mod,
            "google.oauth2.service_account": service_account_mod,
            "google.auth": auth_mod,
            "google.auth.transport": transport_mod,
            "google.auth.transport.requests": requests_mod,
        }

        with patch.dict(sys.modules, fake_modules), \
             patch("scraper.notifier.requests.post", return_value=mock_resp) as mock_post:
            notifier = FCMNotifier(service_account_env=fake_sa)
            self.assertTrue(notifier.enabled)
            summary = notifier.notify_many(
                [
                    {
                        "id": "abc123",
                        "board": "ossc",
                        "region": "odisha",
                        "qualification": "grad",
                        "category": "admit",
                        "title": "Download Admission Letter",
                        "url": "https://www.ossc.gov.in/Public/OSSC/Default.aspx",
                        "published_date": "2026-12-18",
                    }
                ]
            )
            self.assertEqual(summary, {"sent": 1, "skipped": 0, "failed": 0})
            mock_post.assert_called_once()
            call_args, call_kwargs = mock_post.call_args
            self.assertEqual(
                call_args[0],
                "https://fcm.googleapis.com/v1/projects/niyukti-test/messages:send",
            )
            self.assertEqual(
                call_kwargs["json"]["message"]["condition"],
                "'board_ossc' in topics && ('qual_grad' in topics || 'qual_general' in topics) && 'cat_admit' in topics",
            )


class BaseScraperTests(unittest.TestCase):
    def test_parse_date_formats(self):
        self.assertEqual(parse_date("2026-12-18T13:33:03.183Z"), ("2026-12-18", "2026-12-18T13:33:03Z"))
        self.assertEqual(parse_date("16 Dec - 2026"), ("2026-12-16", ""))
        self.assertEqual(parse_date("Dec 14 2026"), ("2026-12-14", ""))
        self.assertEqual(parse_date("dated - 11.12.2026"), ("2026-12-11", ""))

    def test_ssl_fallback_and_retries(self):
        scraper = _DummyScraper(max_attempts=2, backoff_factor=0.0)
        ok_resp = MagicMock(status_code=200)
        ok_resp.raise_for_status.return_value = None

        with patch.object(
            scraper.http_client,
            "_do_curl_request",
            side_effect=[
                requests.exceptions.SSLError("certificate verify failed"),
                ok_resp,
            ],
        ) as curl_mock:
            resp = scraper.get("https://www.ossc.gov.in/Public/OSSC/Default.aspx")
            self.assertIs(resp, ok_resp)
            self.assertTrue(scraper._ssl_fallback_used)
            self.assertEqual(curl_mock.call_count, 2)
            self.assertTrue(curl_mock.call_args_list[0].kwargs["verify"])
            self.assertFalse(curl_mock.call_args_list[1].kwargs["verify"])

    def test_timeout_retry_then_success(self):
        scraper = _DummyScraper(max_attempts=3, backoff_factor=0.0)
        ok_resp = MagicMock(status_code=200)
        ok_resp.raise_for_status.return_value = None

        with patch.object(
            scraper.http_client,
            "_do_curl_request",
            side_effect=[requests.exceptions.ReadTimeout("timed out"), ok_resp],
        ) as req_mock:
            resp = scraper.get("https://ssc.gov.in/")
            self.assertIs(resp, ok_resp)
            self.assertEqual(req_mock.call_count, 2)

    def test_run_isolates_failure(self):
        scraper = _DummyScraper(exc=requests.exceptions.ConnectTimeout("portal down"), max_retries=0)
        outcome = scraper.run()
        self.assertFalse(outcome.healthy)
        self.assertEqual(outcome.status, "error")
        self.assertIn("ConnectTimeout", outcome.error or "")


class BoardParserTests(unittest.TestCase):
    def test_ocac_parser_for_opsc_and_ossc(self):
        sample_html = """
        <ul>
          <li>
            <div class="listing_date"><div class="datebox">
              <h2><span class="month">16</span></h2><span class="Date">Dec</span><span> - </span><span class="year">2026</span>
            </div></div>
            <div class="listing_content">
              <span class="content_title"><span>Assistant Horticulture Officer - Interview Notice</span></span>
              <span class="content_extra"><span>Check schedule</span></span>
            </div>
            <div class="listing_action">
              <a class="button_pdf" href="javascript:__doPostBack('ctl00$ctl15','')">View Pdf</a>
            </div>
          </li>
          <li>
            <div class="listing_date"><div class="datebox">
              <h2><span class="month">15</span></h2><span class="Date">Dec</span><span> - </span><span class="year">2026</span>
            </div></div>
            <div class="listing_content">
              <span class="content_title"><span>Direct Link Notice</span></span>
            </div>
            <div class="listing_action">
              <a href="../Uploads/direct_notice.pdf">View Pdf</a>
            </div>
          </li>
        </ul>
        """
        opsc = OPSCScraper()
        items = opsc.parse_html(sample_html)
        self.assertEqual(len(items), 2)
        self.assertEqual(items[0]["published_date"], "2026-12-16")
        self.assertEqual(items[0]["url"], opsc.base_url)
        self.assertEqual(items[0]["extra"], "Check schedule")
        self.assertEqual(items[1]["url"], "https://www.opsc.gov.in/Public/Uploads/direct_notice.pdf")

        ossc = OSSCScraper()
        self.assertEqual(ossc.board_id, "ossc")

    def test_osssc_parser(self):
        sample_html = """
        <table id="generic_masterpage1_gv_UR">
          <tr><th>Date</th><th>Title</th></tr>
          <tr>
            <td>Dec 14 2026</td>
            <td><a href="javascript:__doPostBack('ctl00$gv_UR$ctl02$lnk','')">Notification No. 3863----- EXTENSION OF DATELINE FOR MEDICAL LABORATORY TECHNICIAN-2026</a></td>
          </tr>
          <tr>
            <td></td>
            <td><a href="javascript:WebForm_DoPostBackWithOptions(...)">See More</a></td>
          </tr>
        </table>
        """
        osssc = OSSSCScraper()
        items = osssc.parse_html(sample_html)
        self.assertEqual(len(items), 1)
        self.assertEqual(items[0]["published_date"], "2026-12-14")
        self.assertEqual(
            items[0]["title"],
            "Notification No. 3863 - EXTENSION OF DATELINE FOR MEDICAL LABORATORY TECHNICIAN-2026",
        )
        self.assertEqual(items[0]["url"], osssc.base_url)

    def test_ssc_attachment_url_and_unescape(self):
        ssc = SSCScraper()
        fake_payload = {
            "statusCode": "200",
            "data": [
                {
                    "id": "n1",
                    "headline": "Sub Inspector in Delhi Police &amp; CAPFs Examination 2026",
                    "contentType": "results",
                    "createdAt": "2026-12-15T12:44:20.774Z",
                    "attachments": [
                        {"path": r"uploads\masterData\Results\writeup.pdf", "documentType": "writeup"},
                        {"path": r"uploads\masterData\Results\SI List 1.pdf", "documentType": None},
                    ],
                }
            ],
        }
        mock_resp = MagicMock()
        mock_resp.json.return_value = fake_payload
        with patch.object(ssc, "get", return_value=mock_resp):
            items = ssc._fetch_section("results", 10)
        self.assertEqual(len(items), 1)
        self.assertEqual(items[0]["title"], "Sub Inspector in Delhi Police & CAPFs Examination 2026")
        self.assertEqual(
            items[0]["url"],
            "https://ssc.gov.in/api/attachment/uploads/masterData/Results/SI%20List%201.pdf",
        )
        self.assertEqual(items[0]["published_date"], "2026-12-15")


class OrchestratorAndDiffTests(unittest.TestCase):
    def test_partial_failure_diff_and_cap_300(self):
        with tempfile.TemporaryDirectory() as tmp:
            data_dir = Path(tmp)

            # Seed run with 305 notices across two boards (should cap at 300 newest-first).
            ssc_scraper = _DummyScraper(
                items=[
                    {
                        "id": f"ssc_{i:03d}",
                        "title": f"SSC Combined Graduate Level Notice {i}",
                        "url": f"https://ssc.gov.in/api/attachment/n{i}.pdf",
                        "board": "ssc",
                        "board_name": "SSC",
                        "region": "central",
                        "published_date": f"2026-{(i % 12) + 1:02d}-{(i % 28) + 1:02d}",
                        "published_at": "",
                        "source_section": "notice-boards",
                        "extra": "",
                    }
                    for i in range(304)
                ],
                max_retries=0,
            )
            ssc_scraper.board_id = "ssc"
            ssc_scraper.board_name = "SSC"
            ssc_scraper.region = "central"

            opsc_scraper = _DummyScraper(
                items=[
                    {
                        "id": "opsc_001",
                        "title": "OPSC Medical Officer Result",
                        "url": "https://www.opsc.gov.in/Public/OPSC/Default.aspx",
                        "board": "opsc",
                        "board_name": "OPSC",
                        "region": "odisha",
                        "published_date": "2026-12-18",
                        "published_at": "",
                        "source_section": "whats_new",
                        "extra": "",
                    }
                ],
                max_retries=0,
            )
            opsc_scraper.board_id = "opsc"
            opsc_scraper.board_name = "OPSC"
            opsc_scraper.region = "odisha"

            notifier = FCMNotifier(service_account_env="")
            res1 = run_pipeline(
                data_dir=data_dir,
                scrapers=[ssc_scraper, opsc_scraper],
                notifier=notifier,
            )
            self.assertTrue(res1["notices_changed"])
            self.assertEqual(res1["status"]["overall_status"], "ok")
            self.assertEqual(res1["status"]["total_notices_stored"], MAX_NOTICES)

            notices_data = json.loads((data_dir / "notices.json").read_text(encoding="utf-8"))
            self.assertEqual(len(notices_data["notices"]), 300)
            dates = [n["published_date"] for n in notices_data["notices"]]
            self.assertEqual(dates, sorted(dates, reverse=True))

            # Second run with identical notices: notices_changed must be False.
            res2 = run_pipeline(
                data_dir=data_dir,
                scrapers=[ssc_scraper, opsc_scraper],
                notifier=notifier,
            )
            self.assertFalse(res2["notices_changed"])
            self.assertEqual(res2["status"]["new_notices_found"], 0)

            # Third run: opsc times out, ssc adds 1 brand-new notice -> degraded but preserves opsc_001.
            opsc_timeout = _DummyScraper(exc=requests.exceptions.ConnectTimeout("timed out"), max_retries=0)
            opsc_timeout.board_id = "opsc"
            opsc_timeout.board_name = "OPSC"
            opsc_timeout.region = "odisha"

            ssc_new = _DummyScraper(
                items=[
                    {
                        "id": "ssc_brand_new",
                        "title": "SSC CGL Admit Card Download Notice",
                        "url": "https://ssc.gov.in/api/attachment/new.pdf",
                        "board": "ssc",
                        "board_name": "SSC",
                        "region": "central",
                        "published_date": "2026-12-19",
                        "published_at": "",
                        "source_section": "admit-card",
                        "extra": "",
                    }
                ],
                max_retries=0,
            )
            ssc_new.board_id = "ssc"
            ssc_new.board_name = "SSC"
            ssc_new.region = "central"

            res3 = run_pipeline(
                data_dir=data_dir,
                scrapers=[ssc_new, opsc_timeout],
                notifier=notifier,
            )
            self.assertTrue(res3["notices_changed"])
            self.assertEqual(res3["status"]["overall_status"], "degraded")
            self.assertEqual(res3["status"]["new_notices_found"], 1)
            self.assertFalse(res3["status"]["boards"]["opsc"]["healthy"])
            self.assertIsNotNone(res3["status"]["boards"]["opsc"]["last_success"])

            stored_ids = {
                n["id"] for n in json.loads((data_dir / "notices.json").read_text(encoding="utf-8"))["notices"]
            }
            self.assertIn("ssc_brand_new", stored_ids)
            self.assertIn("opsc_001", stored_ids)


if __name__ == "__main__":
    unittest.main()
