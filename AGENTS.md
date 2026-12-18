# AGENTS.md — Operational Rules for Niyukti

Follow these rules on every task in this repository before committing or pushing code.

## 1. Mandatory Pre-Commit Verification

Always run all verification checks cleanly before staging or committing:

- **Flutter app (`app/`)**:
  ```bash
  cd app
  flutter analyze
  flutter test
  ```
- **Python scraper & classifier (repository root)**:
  ```bash
  python -m unittest discover -s tests -v
  ```

Do not commit or push if any analyzer warning/error or unit/widget test fails.

## 2. Automatic App Version Bumping (`app/pubspec.yaml`)

`.github/workflows/build_release_apk.yml` triggers automatically on pushes to `main` that modify `app/pubspec.yaml` and builds + tags + publishes a GitHub Release when `vX.Y.Z` does not yet exist on `origin`.

- Whenever completing a **major feature, UI upgrade, or important bug fix** in `app/`, automatically bump both the semantic version and Android build number in `app/pubspec.yaml`:
  - New feature / UI upgrade: bump **minor** version and increment `+build` (e.g., `1.0.0+1` -> `1.1.0+2`).
  - Bug fix / patch: bump **patch** version and increment `+build` (e.g., `1.0.0+1` -> `1.0.1+2`).
  - Breaking change: bump **major** version and increment `+build` (e.g., `1.1.0+2` -> `2.0.0+3`).
- Never reuse an already-tagged semantic version or build number.
- Do **not** bump `app/pubspec.yaml` for scraper-only, test-only, or documentation-only changes unless an APK release is intentionally needed.

## 3. Git Sync, Commit & Push Workflow

`.github/workflows/scrape_and_notify.yml` runs hourly and commits updates to `data/notices.json` and `data/status.json` directly on `main`. To avoid non-fast-forward rejections:

1. Verify all tests and static checks pass (`flutter analyze`, `flutter test`, `python -m unittest discover -s tests -v`).
2. Never commit sensitive build artifacts or credentials (`app/android/app/google-services.json`, `app/android/key.properties`, `*.jks`, `*.keystore`, `.env`).
3. Pull and rebase cleanly with the latest remote `main`:
   ```bash
   git pull --rebase origin main
   ```
4. Stage all intended changes, commit with a clear [Conventional Commit](https://www.conventionalcommits.org/) message (`feat:`, `fix:`, `chore:`, `docs:`, `ci:`, `test:`), and push:
   ```bash
   git add <files>
   git commit -m "<type>: <concise summary>"
   git push origin main
   ```

## 4. Architecture Guardrails

- Keep FCM topic naming in `app/lib/constants/board_catalog.dart` (`board_*`, `qual_*`, `cat_*`) strictly synchronized with `scraper/notifier.py` and `scraper/classifier.py`.
- Keep repository coordinates centralized in `app/lib/constants/app_constants.dart` so forks work easily.
- Preserve the independent open-source / government non-affiliation disclaimer in `README.md` and the app's Settings screen.
