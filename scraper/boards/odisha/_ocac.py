"""Shared HTML parser for Odisha OCAC-templated recruitment portals (OPSC, OSSC)."""

from __future__ import annotations

from typing import Any

from bs4 import BeautifulSoup, Tag

from scraper.boards.base import BaseScraper, clean_text, parse_date


class OCACBoardScraper(BaseScraper):
    """Base scraper for Odisha portals using the OCAC ASP.NET listing template."""

    region = "odisha"

    def _extract_date(self, item: Tag, title: str) -> str:
        datebox = item.find(class_="datebox")
        if datebox is not None:
            # Portal template places day number inside .month and month name inside .Date.
            day_el = datebox.find(class_="month")
            month_el = datebox.find(class_="Date")
            year_el = datebox.find(class_="year")
            if day_el and month_el and year_el:
                candidate = f"{day_el.get_text(strip=True)} {month_el.get_text(strip=True)} {year_el.get_text(strip=True)}"
                parsed, _ = parse_date(candidate)
                if parsed:
                    return parsed
            parsed, _ = parse_date(datebox.get_text(" ", strip=True))
            if parsed:
                return parsed

        parsed_from_title, _ = parse_date(title)
        return parsed_from_title

    def _extract_url(self, item: Tag, page_url: str) -> str:
        action_box = item.find(class_="listing_action")
        search_root = action_box if action_box is not None else item
        for anchor in search_root.find_all("a", href=True):
            resolved = self.resolve_url(anchor.get("href"), page_url=page_url)
            if resolved != page_url and resolved != self.base_url:
                return resolved
        return self.base_url

    def parse_html(self, html_text: str, page_url: str | None = None) -> list[dict[str, Any]]:
        """Parse notice list items from OCAC portal HTML."""
        effective_url = page_url or self.base_url
        soup = BeautifulSoup(html_text, "html.parser")
        notices: list[dict[str, Any]] = []
        seen_ids: set[str] = set()

        for item in soup.find_all("li"):
            title_el = item.find(class_="content_title")
            if title_el is None:
                continue

            title = clean_text(title_el.get_text(" ", strip=True))
            if not title:
                continue

            extra_el = item.find(class_="content_extra")
            extra_text = clean_text(extra_el.get_text(" ", strip=True)) if extra_el else ""
            published_date = self._extract_date(item, title)
            notice_url = self._extract_url(item, effective_url)

            notice = self.make_notice(
                title=title,
                url=notice_url,
                published_date=published_date,
                source_section="whats_new",
                extra=extra_text,
            )
            if notice["id"] not in seen_ids:
                seen_ids.add(notice["id"])
                notices.append(notice)

        if not notices:
            raise ValueError(f"No notice items parsed from {effective_url}; portal layout may have changed.")

        return notices

    def fetch_notices(self) -> list[dict[str, Any]]:
        """Fetch and parse latest notices from the portal landing page."""
        response = self.get(self.base_url)
        return self.parse_html(response.text, page_url=str(response.url or self.base_url))
