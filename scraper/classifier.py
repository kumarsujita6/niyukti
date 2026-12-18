"""Rule-based tagger assigning region, board, qualification, and category."""

from __future__ import annotations

import re
from typing import Any

VALID_QUALIFICATIONS = ("10th", "12th", "grad", "pg", "tech", "general")
VALID_CATEGORIES = ("vacancy", "admit", "result", "key", "exam_date", "other")

BOARD_REGION_MAP: dict[str, str] = {
    "ssc": "central",
    "opsc": "odisha",
    "ossc": "odisha",
    "osssc": "odisha",
}

# Ordered by specificity so engineering/medical/technical roles match before generic graduate keywords.
QUALIFICATION_RULES: tuple[tuple[str, tuple[re.Pattern[str], ...]], ...] = (
    (
        "tech",
        (
            re.compile(r"\b(?:assistant\s+executive\s+engineer|assistant\s+engineer|junior\s+engineer|aee|je)\b", re.I),
            re.compile(r"(?<!\w)(?:b\.?\s*tech|m\.?\s*tech|b\.\s*e\.?|polytechnic|diploma|iti)(?!\w)", re.I),
            re.compile(r"\b(?:engineering|technician|lab(?:oratory)?\s+technician|radiographer|pharmacist)\b", re.I),
            re.compile(r"\b(?:nursing\s+officer|staff\s+nurse|anm|gnm|medical\s+officer|dental\s+surgeon)\b", re.I),
            re.compile(r"\b(?:veterinary|ayurvedic|homoeopathic|horticulture|agriculture|fisheries)\b", re.I),
            re.compile(r"\b(?:scientific\s+assistant|technical\s+assistant|draughtsman|surveyor|foreman)\b", re.I),
            re.compile(r"\b(?:programmer|computer\s+operator|system\s+analyst|architect|geologist|chemist)\b", re.I),
        ),
    ),
    (
        "pg",
        (
            re.compile(r"\b(?:post\s*graduate|pgt|post\s+graduate\s+teacher)\b", re.I),
            re.compile(r"(?<!\w)(?:master'?s|m\.?\s*sc|m\.\s*a\.?|m\.?\s*com|m\.?\s*ba|m\.?\s*ca|ph\.?\s*d)(?!\w)", re.I),
            re.compile(r"\b(?:assistant\s+professor|associate\s+professor|lecturer|professor|research\s+officer)\b", re.I),
            re.compile(r"\b(?:hindi\s+translators?|jht|cht)\b", re.I),
        ),
    ),
    (
        "grad",
        (
            re.compile(r"\b(?:cgl|cglre|combined\s+graduate\s+level)\b", re.I),
            re.compile(r"(?<!\w)(?:graduate|bachelor'?s|b\.\s*a\.?|b\.?\s*sc|b\.?\s*com|b\.?\s*ed|degree\s+holder)(?!\w)", re.I),
            re.compile(r"\b(?:aso|assistant\s+section\s+officer|section\s+officer|oas|ocs|odisha\s+civil\s+service)\b", re.I),
            re.compile(r"\b(?:sub[\s-]*inspector|si\s+in\s+delhi\s+police|cpo)\b", re.I),
            re.compile(r"\b(?:public\s+prosecutor|civil\s+judge|judicial\s+service|welfare\s+extension\s+officer)\b", re.I),
            re.compile(r"\b(?:revenue\s+inspector|icds\s+supervisor|auditor|accountant|tax\s+assistant|teacher\s+education)\b", re.I),
            re.compile(r"\b(?:senior\s+secretariat\s+assistant|upper\s+division\s+clerk|udc|ssa)\b", re.I),
            re.compile(r"\b(?:cre|combined\s+recruitment\s+examination)\b", re.I),
        ),
    ),
    (
        "12th",
        (
            re.compile(r"(?:\b10\s*\+\s*2\b|\b12th\b|\bhigher\s+secondary\b|\bintermediate\b)", re.I),
            re.compile(r"\b(?:chsl|combined\s+higher\s+secondary)\b", re.I),
            re.compile(r"\b(?:stenographer|ldc|lower\s+division\s+clerk|jsa|junior\s+secretariat\s+assistant)\b", re.I),
            re.compile(r"\b(?:deo|data\s+entry\s+operator|junior\s+assistant|ari|amin|vaw|sfs)\b", re.I),
            re.compile(r"\b(?:forest\s+guard|excise\s+constable|jail\s+warder|fireman)\b", re.I),
        ),
    ),
    (
        "10th",
        (
            re.compile(r"\b(?:10th|matric|matriculation|high\s+school|class\s*x)\b", re.I),
            re.compile(r"\b(?:mts|multi[\s-]*tasking|havaldar|constable\s*\(gd\)|gd\s+constable|rifleman\s*\(gd\)|constable\b|peon|group[\s-]*d)\b", re.I),
            re.compile(r"\b(?:attendant|chowkidar|sweeper)\b", re.I),
        ),
    ),
)

# Ordered by action urgency and specificity to avoid false 'vacancy' hits on titles
# containing exam names like "Combined Graduate Level Recruitment Examination".
CATEGORY_RULES: tuple[tuple[str, tuple[re.Pattern[str], ...]], ...] = (
    (
        "admit",
        (
            re.compile(r"\b(?:admit\s*card|e[\s-]*admit|hall\s*ticket|call\s*letter|intimation\s*letter)\b", re.I),
            re.compile(r"\b(?:admission\s*(?:certificate|letter)|admit\s+link|admission\s+link)\b", re.I),
            re.compile(r"\b(?:city\s+intimation|exam\s*city|scribe.*entry\s*pass|release\s+of\s+intimation)\b", re.I),
        ),
    ),
    (
        "key",
        (
            re.compile(r"\b(?:answer\s*keys?|tentative\s+keys?|final\s+keys?|provisional\s+keys?|model\s+keys?)\b", re.I),
            re.compile(r"\b(?:response\s*sheets?|inviting\s+objections?|objections?\s*(?:/\s*suggestions?)?.*(?:questions?|answers?|keys?))\b", re.I),
            re.compile(r"\b(?:challenges?\s+thereon|answer\s+key\s+challenge)\b", re.I),
        ),
    ),
    (
        "result",
        (
            re.compile(r"\b(?:results?|merit\s+list|select\s+list|final\s+selection|score\s*card)\b", re.I),
            re.compile(r"\b(?:provisionally\s+(?:shortlisted|selected|recommended)|shortlisted\s+candidates)\b", re.I),
            re.compile(r"\b(?:selected\s+candidates|tentative\s+allocation|marks\s+of\s+(?:selected|candidates))\b", re.I),
            re.compile(r"\b(?:view\s+your\s+marks|cut[\s-]*off|additional\s+list|rejection\s+notice)\b", re.I),
            re.compile(r"\b(?:list\s+of\s+(?:\(\d+\s*nos?\)\s*)?candidates)\b", re.I),
        ),
    ),
    (
        "exam_date",
        (
            re.compile(r"\b(?:exam(?:ination)?\s*(?:date|schedule|programme|program|calendar|time\s*table))\b", re.I),
            re.compile(r"\b(?:programme\s+of\s+(?:preliminary|main|written|skill|practical|computer))\b", re.I),
            re.compile(r"\b(?:conduct\s+of\s+(?:practical|skill|written|preliminary|main|physical|cbt|cbe|exam|test))\b", re.I),
            re.compile(r"\b(?:schedule\s+of\s+(?:exam|interview|viva|document\s+verification|dv|pst|pet|skill))\b", re.I),
            re.compile(r"\b(?:document\s+verification(?:\s+and\s+interview)?\s+notice|interview\s+notice)\b", re.I),
            re.compile(r"\b(?:postponed|rescheduled|revised\s+date|recruitment\s+calendar|ssc\s+calendar)\b", re.I),
        ),
    ),
    (
        "vacancy",
        (
            re.compile(r"\b(?:detailed\s+advertisement|online\s+application\s+form|activation\s+of\s+online\s+application)\b", re.I),
            re.compile(r"\b(?:apply\s+online|inviting\s+applications?|vacanc(?:y|ies)|tentative\s+vacancy)\b", re.I),
            re.compile(r"\b(?:extension\s+of\s+(?:date|dateline|last\s+date).*(?:registration|application|submission))\b", re.I),
            re.compile(r"\b(?:category[\s-]*wise\s+break[\s-]*up|recruitment\s+(?:notice|advertisement)|engagement\s+of)\b", re.I),
            re.compile(r"\b(?:notification\s+for\s+(?:the\s+)?post|direct\s+recruitment)\b", re.I),
        ),
    ),
)

SOURCE_SECTION_CATEGORY_HINTS: dict[str, str] = {
    "results": "result",
    "answer-key": "key",
    "admit-card": "admit",
    "ssc-calendar": "exam_date",
}


def classify_qualification(text: str) -> tuple[str, list[str]]:
    """Identify primary qualification and all matching qualification tags."""
    matched: list[str] = []
    for qual, patterns in QUALIFICATION_RULES:
        if any(p.search(text) for p in patterns):
            matched.append(qual)

    if not matched:
        return "general", ["general"]

    return matched[0], matched


def classify_category(text: str, source_section: str = "") -> str:
    """Identify notice category from title text and optional source section."""
    for category, patterns in CATEGORY_RULES:
        if any(p.search(text) for p in patterns):
            return category

    hint = SOURCE_SECTION_CATEGORY_HINTS.get(source_section.strip().lower())
    if hint in VALID_CATEGORIES:
        return hint

    return "other"


def classify_notice(
    title: str,
    board: str,
    region: str = "",
    source_section: str = "",
    extra: str = "",
) -> dict[str, Any]:
    """Classify a government job notice into region, board, qualification, and category."""
    norm_board = board.strip().lower()
    resolved_region = region.strip().lower() or BOARD_REGION_MAP.get(norm_board, "central")
    combined_text = f"{title} {extra}".strip()

    primary_qual, matched_quals = classify_qualification(combined_text)
    category = classify_category(combined_text, source_section=source_section)

    return {
        "region": resolved_region,
        "board": norm_board,
        "qualification": primary_qual,
        "qualifications": matched_quals,
        "category": category,
    }
