"""Odisha Staff Selection Commission (OSSC) notice scraper for ossc.gov.in."""

from __future__ import annotations

from scraper.boards.odisha._ocac import OCACBoardScraper


class OSSCScraper(OCACBoardScraper):
    """Fetch latest recruitment notices from ossc.gov.in."""

    board_id = "ossc"
    board_name = "Odisha Staff Selection Commission (OSSC)"
    base_url = "https://www.ossc.gov.in/Public/OSSC/Default.aspx"
