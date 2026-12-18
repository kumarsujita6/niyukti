# Niyukti

**Niyukti** is a free, open-source, ad-free, pan-India Government Job Notification Tracker built for exam aspirants so they never miss official recruitment notices, admit cards, answer keys, exam schedules, or results.

Instead of cluttered aggregator blogs and delayed spam alerts, Niyukti scrapes official `.gov.in` portals directly every hour and delivers structured updates straight to a lightweight, offline-first Android app.

---

## Key Features

- **Zero-Login Onboarding**: Pick your Regions & Boards, Qualifications, and Alert Categories in seconds — no email, phone number, or account required.
- **Granular Push Notifications**: Anonymous Firebase Cloud Messaging (FCM) topic subscriptions (`board_*`, `qual_*`, `cat_*`) matched via FCM boolean topic conditions so you only get alerts relevant to your eligibility.
- **Offline-First Caching**: `data/notices.json` and `data/status.json` are cached locally on-device for instant startup offline, with pull-to-refresh and resilient raw GitHub + jsDelivr CDN fallback.
- **Direct Official `.gov.in` Links**: Tapping a notice opens the official government PDF or portal URL directly in Chrome Custom Tabs or your system PDF viewer — zero third-party redirects, zero ads.
- **Pitch-Black AMOLED Dark Mode**: Pure `#000000` AMOLED dark theme by default, with a one-tap Light theme toggle in Settings.
- **Board Health Indicator**: Displays a subtle portal-health banner if any government website is temporarily unreachable or timing out.
- **Saved Bookmarks & All-Notices Feed**: Track important notices offline in **Saved**, or browse **All Notices** unfiltered so edge cases never slip through.
- **In-App Update Checker**: Checks the GitHub Releases API for newer APKs and prompts when an update is available.

---

## Supported Boards

| Region | Code | Recruitment Board | Status |
| :--- | :--- | :--- | :--- |
| Central | `ssc` | Staff Selection Commission (SSC) | Active |
| Odisha | `opsc` | Odisha Public Service Commission (OPSC) | Active |
| Odisha | `ossc` | Odisha Staff Selection Commission (OSSC) | Active |
| Odisha | `osssc` | Odisha Sub-ordinate Staff Selection Commission (OSSSC) | Active |
| Central | `upsc`, `rrb`, `ibps` | UPSC, Railway Recruitment Boards, IBPS | Planned |
| States | `bpsc`, `uppsc`, `mpsc`, etc. | Additional State PSCs & Selection Boards | Planned |

> The Android app discovers newly added boards and regions automatically from `data/status.json` and `data/notices.json`, so new Phase 3+ boards appear seamlessly.

---

## Zero-Cost Architecture

Niyukti runs on **$0/month** infrastructure using three decoupled layers:

1. **Scraper & Classifier Pipeline (`scraper/` + `.github/workflows/scrape_and_notify.yml`)**:
   - Python scrapers run hourly on GitHub Actions with retries, SSL fallback for legacy `.gov.in` TLS configurations, and per-board error isolation.
   - Rule-based classifier (`scraper/classifier.py`) tags each notice with `region`, `board`, `qualification`/`qualifications`, and `category`.
   - Diff engine (`scraper/main.py`) updates `data/notices.json` (capped at the newest 300 notices) and `data/status.json` only when changes occur, and triggers FCM HTTP v1 topic-condition alerts (`scraper/notifier.py`) for newly discovered notices.
2. **Static JSON + FCM Messaging Layer (`data/` + Firebase)**:
   - GitHub raw / jsDelivr CDN serves `data/notices.json` and `data/status.json` globally with zero backend servers or databases.
   - FCM HTTP v1 evaluates expressions such as `'board_ossc' in topics && ('qual_grad' in topics || 'qual_general' in topics) && 'cat_admit' in topics`.
3. **Offline-First Flutter Android App (`app/`, Package ID: `com.niyukti.app`)**:
   - Fetches and caches JSON locally via `SharedPreferences`, syncs topic subscriptions anonymously, and opens official `.gov.in` documents directly.

---

## How to Contribute a New Board

Adding a new government board takes just a few steps:

1. **Create a scraper module** under `scraper/boards/<state_or_central>/<board_id>.py` subclassing `BaseScraper` from `scraper/boards/base.py`:
   ```python
   from scraper.boards.base import BaseScraper, clean_text, parse_date

   class ExampleBoardScraper(BaseScraper):
       board_id = "example"
       board_name = "Example Recruitment Commission"
       region = "central"  # or state slug, e.g., "odisha"
       base_url = "https://example.gov.in/notices"

       def fetch_notices(self):
           resp = self.get(self.base_url)
           # Parse HTML/JSON and return items built via self.make_notice(...)
           ...
   ```
2. **Register the board**:
   - Add the scraper instance to `build_default_scrapers()` in `scraper/main.py` (and `--boards` CLI choices if applicable).
   - Add the board's region mapping to `BOARD_REGION_MAP` in `scraper/classifier.py`.
   - Optionally add friendly metadata in `app/lib/constants/board_catalog.dart` (existing builds will also pick up the new board dynamically from `data/status.json`).
3. **Write unit tests** in `tests/test_phase1.py` with mocked HTML/JSON fixtures (do not rely on live `.gov.in` network calls in unit tests).
4. **Run the test suite and open a Pull Request**:
   ```bash
   python -m unittest discover -s tests -v
   ```

---

## Local Development & GitHub Secrets Setup

### Running the Scraper Locally

```bash
python -m venv .venv
# Activate .venv, then:
pip install -r scraper/requirements.txt
python scraper/main.py --dry-run
python -m unittest discover -s tests -v
```

### Running the Flutter Android App Locally

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

> **Forking Niyukti:** Update `githubOwner`, `githubRepo`, and `githubBranch` in `app/lib/constants/app_constants.dart` to point to your fork.

### GitHub Secrets Setup (Optional for Personal / Fork Deployments)

All workflows degrade gracefully if optional secrets are not configured:

| Secret | Workflow | Purpose |
| :--- | :--- | :--- |
| `FIREBASE_SERVICE_ACCOUNT` | `scrape_and_notify.yml` | Firebase service account JSON for sending FCM HTTP v1 push notifications. Skipped gracefully if unset. |
| `GOOGLE_SERVICES_JSON` | `build_release_apk.yml` | Raw or base64-encoded `google-services.json` decoded into `app/android/app/google-services.json`. Builds without Firebase if unset. |
| `KEYSTORE_BASE64` | `build_release_apk.yml` | Base64-encoded Android release keystore (`.jks`). Falls back to debug signing if unset. |
| `KEYSTORE_PASSWORD` | `build_release_apk.yml` | Keystore password for permanent release signing. |
| `KEY_ALIAS` | `build_release_apk.yml` | Signing key alias inside the keystore. |
| `KEY_PASSWORD` | `build_release_apk.yml` | Signing key password. |

Bumping `version` in `app/pubspec.yaml` (for example `1.0.0+1` -> `1.1.0+2`) on `main` automatically triggers `.github/workflows/build_release_apk.yml` to build `niyukti-vX.Y.Z.apk`, create the matching GitHub tag, and publish a GitHub Release.

---

## Disclaimer & License

**Disclaimer:** Niyukti is an independent, community-driven open-source project and is **not** affiliated with, endorsed by, or connected to the Government of India, the Government of Odisha, SSC, OPSC, OSSC, OSSSC, or any other government body or recruitment commission. All notices link directly to official `.gov.in` portals and PDFs — always verify eligibility, dates, and instructions on the official website before applying.

Licensed under the [MIT License](LICENSE).
