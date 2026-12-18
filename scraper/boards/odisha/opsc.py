"""Odisha Public Service Commission (OPSC) notice scraper for opsc.gov.in."""

from __future__ import annotations

from scraper.boards.odisha._ocac import OCACBoardScraper


class OPSCScraper(OCACBoardScraper):
    """Fetch latest recruitment notices from opsc.gov.in."""

    board_id = "opsc"
    board_name = "Odisha Public Service Commission (OPSC)"
    base_url = "https://www.opsc.gov.in/Public/OPSC/Default.aspx"
