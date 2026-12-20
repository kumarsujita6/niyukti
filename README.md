# Niyukti

**Niyukti** is a free, open-source, ad-free, pan-India Government Job Notification Tracker built for exam aspirants so they never miss official recruitment notices, admit cards, answer keys, exam schedules, corrigenda, or results.

Instead of cluttered aggregator blogs and delayed spam alerts, Niyukti scrapes official `.gov.in` portals directly every hour, parses bureaucratic headlines into crisp structured metadata, and delivers updates straight to a lightweight, offline-first Android app.

---

## What's New in v2.0.0

- **Resilient `curl_cffi` Scraper (`scraper/boards/http_client.py`)**: Uses Chrome TLS fingerprint impersonation (`impersonate="chrome"`), realistic headers, 3-attempt exponential-backoff retries, and automatic SSL/legacy-TLS fallback for stubborn `.gov.in` portals (SSC, OPSC, OSSC, OSSSC).
- **Merge-Without-Wipe Safety**: Board outages or timeouts never erase previously scraped notices — existing cached entries are preserved by stable ID while exact failure reasons and timestamps are recorded in `data/status.json`.
- **Structured Notice Parsing (`scraper/classifier.py`)**: Every notice retains its raw `title` for backward compatibility and adds:
  - `clean_title` — prefix-stripped, casing-normalized headline (no `Notification No.` prefixes or ALL-CAPS walls of text)
  - `ref_number` — extracted advertisement/corrigendum/reference number
  - `notice_type` — `Corrigendum`, `Extension`, `Admit Card`, `Result`, `Answer Key`, `Exam Date`, `Vacancy`, or `Notice`
  - `is_corrigendum` — boolean flag for corrigenda, addenda, and deadline extensions
  - `deadline_date` — ISO `YYYY-MM-DD` when a closing or exam date is explicitly mentioned
- **Exam Tracker UI Overhaul (`app/`)**:
  - Redesigned notice cards with 4px category-coded accent strips, `Corrigendum` / `Ends in Xd` urgency pills, reference number chips, qualification tags, and unread indicators.
  - **Notice Detail Bottom Sheet**: Full `clean_title`, expandable `Original Official Text`, copyable `ref_number`, direct official link CTA, Save/Share actions, and one-tap Google Calendar **Add Reminder** (no extra native plugin).
  - **Sticky Date Grouping on For You**: Strictly personalized feed organized under **Today**, **This Week**, and **Earlier** headers with a **Mark all read** action.
  - **De-escalated Portal Health**: Compact AppBar health pill opening a detailed **Portal Status Bottom Sheet**, plus per-board health dots on the All Notices filter chips.
  - **Cleaner Settings**: Developer FCM topic counts and cache diagnostics live inside a collapsible **Sync & Diagnostics** tile alongside **Check for Updates**.
- **Hardened CI/CD**: Shallow hourly scraper checkout (`fetch-depth: 1`), release-keystore signing guard + `.sha256` checksum attachment in `build_release_apk.yml`, and dedicated `python_ci.yml` running `pytest`.

---

## Key Features

- **Zero-Login Onboarding**: Pick your Regions & Boards, Qualifications, and Alert Categories in seconds — no email, phone number, or account required.
- **Granular Push Notifications**: Anonymous Firebase Cloud Messaging (FCM) topic subscriptions (`board_*`, `qual_*`, `cat_*`) matched via FCM boolean topic conditions so you only get alerts relevant to your eligibility.
- **Offline-First Caching & Read Tracking**: `data/notices.json`, `data/status.json`, bookmarks, and read states (`read_ids`) are cached locally via `SharedPreferences` for instant startup offline, with raw GitHub + jsDelivr CDN fallback.
- **Direct Official `.gov.in` Links**: Opens official government PDFs and portals directly in Chrome Custom Tabs or your system PDF viewer — zero third-party redirects, zero ads.
- **Pitch-Black AMOLED Dark Mode**: Pure `#000000` AMOLED dark theme by default, with a one-tap Light theme toggle in Settings.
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

> The Android app discovers newly added boards and regions automatically from `data/status.json` and `data/notices.json`.

---

## Zero-Cost Architecture

Niyukti runs on **$0/month** infrastructure using three decoupled layers:

1. **Scraper & Classifier Pipeline (`scraper/` + `.github/workflows/scrape_and_notify.yml`)**:
   - Python scrapers powered by `curl_cffi` run hourly on GitHub Actions with Chrome TLS impersonation, retries, SSL fallback, and per-board error isolation.
   - Rule-based classifier & parser (`scraper/classifier.py`) tags each notice with `region`, `board`, `qualification`/`qualifications`, `category`, `clean_title`, `ref_number`, `notice_type`, `is_corrigendum`, and `deadline_date`.
   - Diff engine (`scraper/main.py`) merges fresh notices safely without wiping failed boards, caps `data/notices.json` at the newest 300 entries, writes `data/status.json`, and sends FCM HTTP v1 topic-condition alerts (`scraper/notifier.py`) for newly discovered notices.
2. **Static JSON + FCM Messaging Layer (`data/` + Firebase)**:
   - GitHub raw / jsDelivr CDN serves `data/notices.json` and `data/status.json` globally with zero backend servers or databases.
   - FCM HTTP v1 evaluates expressions such as `'board_ossc' in topics && ('qual_grad' in topics || 'qual_general' in topics) && 'cat_admit' in topics`.
3. **Offline-First Flutter Android App (`app/`, Package ID: `com.niyukti.app`)**:
   - Fetches and caches JSON locally via `SharedPreferences`, tracks read/bookmarked notices offline, syncs anonymous FCM topics, and opens official `.gov.in` documents directly.

---

## How to Contribute a New Board

1. **Create a scraper module** under `scraper/boards/<state_or_central>/<board_id>.py` subclassing `BaseScraper` from `scraper/boards/base.py` (it automatically inherits `ResilientHttpClient` with `curl_cffi` Chrome impersonation, retries, and SSL fallback).
2. **Register the board**:
   - Add the scraper instance to `build_default_scrapers()` in `scraper/main.py` (and `--boards` CLI choices).
   - Add the board's region mapping to `BOARD_REGION_MAP` in `scraper/classifier.py`.
   - Optionally add friendly metadata in `app/lib/constants/board_catalog.dart`.
3. **Write unit tests** in `tests/` with mocked HTML/JSON fixtures (no live `.gov.in` network calls in unit tests).
4. **Run verification and open a Pull Request**:
   ```bash
   pytest -v
   ```

---

## Local Development & GitHub Secrets Setup

### Running the Scraper Locally

```bash
python -m venv .venv
# Activate .venv, then:
pip install -r scraper/requirements.txt
python scraper/main.py --dry-run
pytest -v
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

### GitHub Secrets Setup

| Secret | Workflow | Purpose |
| :--- | :--- | :--- |
| `FIREBASE_SERVICE_ACCOUNT` | `scrape_and_notify.yml` | Firebase service account JSON for sending FCM HTTP v1 push notifications. Skipped gracefully if unset. |
| `GOOGLE_SERVICES_JSON` | `build_release_apk.yml` | Raw or base64-encoded `google-services.json` decoded into `app/android/app/google-services.json`. Builds without Firebase if unset. |
| `KEYSTORE_BASE64` | `build_release_apk.yml` | Base64-encoded Android release keystore (`.jks`). Required for publishing GitHub Releases. |
| `KEYSTORE_PASSWORD` | `build_release_apk.yml` | Keystore password for permanent release signing. |
| `KEY_ALIAS` | `build_release_apk.yml` | Signing key alias inside the keystore. |
| `KEY_PASSWORD` | `build_release_apk.yml` | Signing key password. |

Bumping `version` in `app/pubspec.yaml` (for example `2.0.0+2` -> `2.1.0+3`) on `main` automatically triggers `.github/workflows/build_release_apk.yml` to verify release-keystore signing, build `niyukti-vX.Y.Z.apk` and its `.sha256` checksum, create the matching GitHub tag, and publish a GitHub Release.

---

## Disclaimer & License

**Disclaimer:** Niyukti is an independent, community-driven open-source project and is **not** affiliated with, endorsed by, or connected to the Government of India, the Government of Odisha, SSC, OPSC, OSSC, OSSSC, or any other government body or recruitment commission. All notices link directly to official `.gov.in` portals and PDFs — always verify eligibility, dates, and instructions on the official website before applying.

Licensed under the [MIT License](LICENSE).
