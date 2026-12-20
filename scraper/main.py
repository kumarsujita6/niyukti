"""Orchestrator, diff engine, and data writer for the job notification tracker."""

from __future__ import annotations

import argparse
import json
import logging
import sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any, Sequence

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scraper.boards.base import BaseScraper, ScrapeOutcome, utc_now_iso
from scraper.boards.central.ssc import SSCScraper
from scraper.boards.odisha.opsc import OPSCScraper
from scraper.boards.odisha.ossc import OSSCScraper
from scraper.boards.odisha.osssc import OSSSCScraper
from scraper.classifier import classify_notice
from scraper.notifier import FCMNotifier

logger = logging.getLogger(__name__)

MAX_NOTICES = 300
DEFAULT_DATA_DIR = REPO_ROOT / "data"


def build_default_scrapers() -> list[BaseScraper]:
    """Instantiate all Phase 1 government board scrapers."""
    return [
        SSCScraper(),
        OPSCScraper(),
        OSSCScraper(),
        OSSSCScraper(),
    ]


def _load_json_dict(path: Path) -> dict[str, Any]:
    if not path.is_file():
        return {}
    raw = path.read_text(encoding="utf-8").strip()
    if not raw:
        return {}
    data = json.loads(raw)
    if not isinstance(data, dict):
        return {}
    return data


def _write_json_atomic(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(path)


def load_existing_notices(path: Path) -> tuple[list[dict[str, Any]], bool]:
    """Load previously stored notices and whether notices.json already exists."""
    if not path.is_file():
        return [], False
    try:
        data = _load_json_dict(path)
    except json.JSONDecodeError as exc:
        logger.warning("Failed parsing existing %s (%s); starting fresh.", path, exc)
        return [], False
    notices = data.get("notices")
    if not isinstance(notices, list):
        return [], True
    return [n for n in notices if isinstance(n, dict) and n.get("id")], True


def load_existing_board_statuses(path: Path) -> dict[str, dict[str, Any]]:
    """Load previous per-board status entries keyed by board ID."""
    if not path.is_file():
        return {}
    try:
        data = _load_json_dict(path)
    except json.JSONDecodeError:
        return {}
    boards = data.get("boards")
    if not isinstance(boards, dict):
        return {}
    return {str(k): v for k, v in boards.items() if isinstance(v, dict)}


def _build_classified_notice(raw: dict[str, Any], scraped_at: str) -> dict[str, Any]:
    tags = classify_notice(
        title=str(raw.get("title", "")),
        board=str(raw.get("board", "")),
        region=str(raw.get("region", "")),
        source_section=str(raw.get("source_section", "")),
        extra=str(raw.get("extra", "")),
    )
    return {
        "id": str(raw["id"]),
        "title": str(raw.get("title", "")),
        "clean_title": tags["clean_title"],
        "ref_number": tags["ref_number"],
        "notice_type": tags["notice_type"],
        "is_corrigendum": tags["is_corrigendum"],
        "deadline_date": tags["deadline_date"],
        "url": str(raw.get("url", "")),
        "region": tags["region"],
        "board": tags["board"],
        "board_name": str(raw.get("board_name", "")),
        "qualification": tags["qualification"],
        "qualifications": tags["qualifications"],
        "category": tags["category"],
        "published_date": str(raw.get("published_date", "")),
        "published_at": str(raw.get("published_at", "")),
        "scraped_at": scraped_at,
        "source_section": str(raw.get("source_section", "")),
        "extra": str(raw.get("extra", "")),
    }


_ENRICHED_FIELDS = ("clean_title", "ref_number", "notice_type", "is_corrigendum", "deadline_date")


def _ensure_enriched_notice(item: dict[str, Any]) -> dict[str, Any]:
    """Backfill v2 structured fields on cached historical notices without dropping existing data."""
    if all(key in item for key in _ENRICHED_FIELDS) and item.get("clean_title"):
        return item
    tags = classify_notice(
        title=str(item.get("title", "")),
        board=str(item.get("board", "")),
        region=str(item.get("region", "")),
        source_section=str(item.get("source_section", "")),
        extra=str(item.get("extra", "")),
    )
    enriched = dict(item)
    for key in _ENRICHED_FIELDS:
        if key not in enriched or (key == "clean_title" and not enriched.get(key)):
            enriched[key] = tags[key]
    return enriched


def merge_and_diff_notices(
    existing_notices: list[dict[str, Any]],
    outcomes: Sequence[ScrapeOutcome],
    run_timestamp: str,
    max_notices: int = MAX_NOTICES,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, int]]:
    """Merge fresh scrape results with existing notices, returning (capped_notices, new_notices, new_by_board)."""
    existing_by_id: dict[str, dict[str, Any]] = {
        str(item["id"]): dict(item) for item in existing_notices if item.get("id")
    }
    merged_by_id: dict[str, dict[str, Any]] = {}
    new_notices: list[dict[str, Any]] = []

    # Insert fresh notices first so newest-first stable sort preserves portal order on ties.
    for outcome in outcomes:
        if not outcome.healthy:
            continue
        for raw in outcome.notices:
            notice_id = str(raw.get("id", ""))
            if not notice_id or notice_id in merged_by_id:
                continue

            prior = existing_by_id.get(notice_id)
            if prior is None:
                classified = _build_classified_notice(raw, scraped_at=run_timestamp)
                merged_by_id[notice_id] = classified
                new_notices.append(classified)
            else:
                preserved_scraped_at = str(prior.get("scraped_at") or run_timestamp)
                updated = _build_classified_notice(raw, scraped_at=preserved_scraped_at)
                if not updated["published_at"] and prior.get("published_at"):
                    updated["published_at"] = str(prior["published_at"])
                merged_by_id[notice_id] = updated

    # Preserve remaining historical notices (including from boards that timed out this run).
    for item in existing_notices:
        notice_id = str(item.get("id", ""))
        if notice_id and notice_id not in merged_by_id:
            merged_by_id[notice_id] = _ensure_enriched_notice(item)

    merged_list = list(merged_by_id.values())
    merged_list.sort(
        key=lambda n: (
            str(n.get("published_date") or ""),
            str(n.get("published_at") or ""),
            str(n.get("scraped_at") or ""),
        ),
        reverse=True,
    )
    capped = merged_list[:max_notices]
    retained_ids = {str(n["id"]) for n in capped}

    # Only report/notify notices that actually entered the retained top-N window.
    retained_new_notices = [n for n in new_notices if str(n["id"]) in retained_ids]
    retained_new_by_board: dict[str, int] = defaultdict(int)
    for n in retained_new_notices:
        retained_new_by_board[str(n["board"])] += 1

    return capped, retained_new_notices, dict(retained_new_by_board)


def run_scrapers_independently(scrapers: Sequence[BaseScraper]) -> list[ScrapeOutcome]:
    """Run all board scrapers concurrently with independent error isolation."""
    if not scrapers:
        return []

    outcomes_by_idx: dict[int, ScrapeOutcome] = {}
    with ThreadPoolExecutor(max_workers=min(len(scrapers), 4)) as pool:
        future_to_idx = {pool.submit(scraper.run): idx for idx, scraper in enumerate(scrapers)}
        for future in as_completed(future_to_idx):
            idx = future_to_idx[future]
            scraper = scrapers[idx]
            try:
                outcomes_by_idx[idx] = future.result()
            except Exception as exc:  # Defensive fallback; BaseScraper.run already traps errors.
                outcomes_by_idx[idx] = ScrapeOutcome(
                    board=scraper.board_id,
                    board_name=scraper.board_name,
                    region=scraper.region,
                    url=scraper.base_url,
                    status="error",
                    healthy=False,
                    last_checked=utc_now_iso(),
                    notices=[],
                    error=f"{type(exc).__name__}: {exc}",
                )

    return [outcomes_by_idx[i] for i in range(len(scrapers))]


def run_pipeline(
    data_dir: Path = DEFAULT_DATA_DIR,
    scrapers: Sequence[BaseScraper] | None = None,
    notifier: FCMNotifier | None = None,
    max_notices: int = MAX_NOTICES,
    notify_initial: bool = False,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Execute end-to-end scrape, diff, persist, and notify workflow."""
    run_ts = utc_now_iso()
    notices_path = data_dir / "notices.json"
    status_path = data_dir / "status.json"

    active_scrapers = list(scrapers) if scrapers is not None else build_default_scrapers()
    existing_notices, had_existing_file = load_existing_notices(notices_path)
    previous_statuses = load_existing_board_statuses(status_path)

    outcomes = run_scrapers_independently(active_scrapers)
    final_notices, new_notices, new_by_board = merge_and_diff_notices(
        existing_notices=existing_notices,
        outcomes=outcomes,
        run_timestamp=run_ts,
        max_notices=max_notices,
    )

    # Notify only on newly discovered notices (skip flooding on initial bootstrap unless requested).
    active_notifier = notifier if notifier is not None else FCMNotifier()
    if dry_run:
        notification_summary = {
            "sent": 0,
            "skipped": len(new_notices),
            "failed": 0,
            "reason": "dry_run",
        }
    elif not had_existing_file and not notify_initial and new_notices:
        logger.info(
            "Initial seed run detected (%s did not exist); skipping push notifications for %d seeded notice(s).",
            notices_path,
            len(new_notices),
        )
        notification_summary = {
            "sent": 0,
            "skipped": len(new_notices),
            "failed": 0,
            "reason": "initial_seed",
        }
    else:
        notification_summary = active_notifier.notify_many(new_notices)

    # Persist data/notices.json only if contents actually changed.
    notices_changed = (not had_existing_file) or (final_notices != existing_notices)
    if not dry_run and notices_changed:
        notices_payload = {
            "version": 1,
            "updated_at": run_ts,
            "total": len(final_notices),
            "max_notices": max_notices,
            "notices": final_notices,
        }
        _write_json_atomic(notices_path, notices_payload)
        logger.info("Wrote %d notice(s) to %s.", len(final_notices), notices_path)
    elif not dry_run:
        logger.info("No notice changes detected; keeping %s untouched.", notices_path)

    board_statuses: dict[str, dict[str, Any]] = {}
    healthy_count = 0
    for outcome in outcomes:
        prev = previous_statuses.get(outcome.board, {})
        last_success = outcome.last_checked if outcome.healthy else prev.get("last_success")
        last_error_at = prev.get("last_error_at") if outcome.healthy else outcome.last_checked
        if outcome.healthy:
            healthy_count += 1
        board_statuses[outcome.board] = {
            "board": outcome.board,
            "board_name": outcome.board_name,
            "region": outcome.region,
            "url": outcome.url,
            "status": outcome.status,
            "healthy": outcome.healthy,
            "last_checked": outcome.last_checked,
            "last_success": last_success,
            "last_error_at": last_error_at,
            "notices_fetched": len(outcome.notices),
            "new_notices": new_by_board.get(outcome.board, 0),
            "duration_ms": outcome.duration_ms,
            "ssl_fallback": outcome.ssl_fallback,
            "error": outcome.error,
        }

    total_boards = len(outcomes)
    if healthy_count == total_boards:
        overall_status = "ok"
    elif healthy_count > 0:
        overall_status = "degraded"
    else:
        overall_status = "error"

    status_payload = {
        "version": 1,
        "last_checked": run_ts,
        "overall_status": overall_status,
        "healthy_boards": healthy_count,
        "total_boards": total_boards,
        "total_notices_stored": len(final_notices),
        "new_notices_found": len(new_notices),
        "notification_summary": notification_summary,
        "boards": board_statuses,
    }
    if not dry_run:
        _write_json_atomic(status_path, status_payload)
        logger.info("Wrote board health summary to %s (overall_status=%s).", status_path, overall_status)

    return {
        "notices_changed": notices_changed,
        "new_notices": new_notices,
        "status": status_payload,
    }


def _parse_args(argv: Sequence[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Pan-India Government Job Notification Tracker")
    parser.add_argument(
        "--data-dir",
        type=Path,
        default=DEFAULT_DATA_DIR,
        help="Directory where notices.json and status.json are stored (default: data/).",
    )
    parser.add_argument(
        "--boards",
        nargs="+",
        choices=["ssc", "opsc", "ossc", "osssc"],
        help="Optional subset of board IDs to scrape.",
    )
    parser.add_argument(
        "--notify-initial",
        action="store_true",
        help="Send FCM notifications even on initial run when data/notices.json does not yet exist.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Run scrapers and classifier without writing data files or sending notifications.",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Exit with non-zero code if all boards fail.",
    )
    parser.add_argument(
        "--log-level",
        default="INFO",
        choices=["DEBUG", "INFO", "WARNING", "ERROR"],
        help="Logging verbosity (default: INFO).",
    )
    return parser.parse_args(argv)


def main(argv: Sequence[str] | None = None) -> int:
    """CLI entry point for the scraper and notification pipeline."""
    args = _parse_args(argv)
    logging.basicConfig(
        level=getattr(logging, args.log_level),
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
    )

    scrapers = build_default_scrapers()
    if args.boards:
        selected = set(args.boards)
        scrapers = [s for s in scrapers if s.board_id in selected]

    result = run_pipeline(
        data_dir=args.data_dir,
        scrapers=scrapers,
        notify_initial=args.notify_initial,
        dry_run=args.dry_run,
    )
    status = result["status"]
    logger.info(
        "Completed run: overall_status=%s healthy=%d/%d stored=%d new=%d",
        status["overall_status"],
        status["healthy_boards"],
        status["total_boards"],
        status["total_notices_stored"],
        status["new_notices_found"],
    )

    if args.strict and status["healthy_boards"] == 0:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
