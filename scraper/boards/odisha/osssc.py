"""Odisha Sub-ordinate Staff Selection Commission (OSSSC) notice scraper for osssc.gov.in."""

from __future__ import annotations

import re
from typing import Any

from bs4 import BeautifulSoup, Tag

from scraper.boards.base import BaseScraper, clean_text, parse_date


class OSSSCScraper(BaseScraper):
    """Fetch latest recruitment notices from osssc.gov.in."""

    board_id = "osssc"
    board_name = "Odisha Sub-ordinate Staff Selection Commission (OSSSC)"
    region = "odisha"
    base_url = "https://www.osssc.gov.in/Public/OSSSC/Default.aspx"

    def _find_notice_table(self, soup: BeautifulSoup) -> Tag | None:
        table = soup.find("table", id="generic_masterpage1_gv_UR")
        if table is not None:
            return table

        table = soup.find("table", id=re.compile(r"gv_UR$", re.I))
        if table is not None:
            return table

        for candidate in soup.find_all("table"):
            if candidate.find("a", href=re.compile(r"gv_UR", re.I)):
                return candidate
        return None

    def parse_html(self, html_text: str, page_url: str | None = None) -> list[dict[str, Any]]:
        """Parse recruitment notification rows from the OSSSC GridView table."""
        effective_url = page_url or self.base_url
        soup = BeautifulSoup(html_text, "html.parser")
        table = self._find_notice_table(soup)
        if table is None:
            raise ValueError(f"Could not locate OSSSC notice table on {effective_url}.")

        notices: list[dict[str, Any]] = []
        seen_ids: set[str] = set()

        for row in table.find_all("tr"):
            if row.find("th"):
                continue

            cells = row.find_all("td")
            if len(cells) < 2:
                continue

            anchor = cells[1].find("a")
            raw_title = anchor.get_text(" ", strip=True) if anchor else cells[1].get_text(" ", strip=True)
            title_norm = re.sub(r"\s*-{3,}\s*", " - ", raw_title)
            title = clean_text(title_norm)
            if not title or title.lower() == "see more":
                continue

            raw_date = clean_text(cells[0].get_text(" ", strip=True))
            published_date, _ = parse_date(raw_date)
            if not published_date:
                published_date, _ = parse_date(title)

            href = anchor.get("href") if anchor else None
            resolved_url = self.resolve_url(href, page_url=effective_url)
            if resolved_url == effective_url:
                resolved_url = self.base_url

            notice = self.make_notice(
                title=title,
                url=resolved_url,
                published_date=published_date,
                source_section="recruitment_news",
            )
            if notice["id"] not in seen_ids:
                seen_ids.add(notice["id"])
                notices.append(notice)

        if not notices:
            raise ValueError(f"No notice rows parsed from {effective_url}; portal layout may have changed.")

        return notices

    def fetch_notices(self) -> list[dict[str, Any]]:
        """Fetch and parse latest notices from osssc.gov.in."""
        response = self.get(self.base_url)
        return self.parse_html(response.text, page_url=str(response.url or self.base_url))
