"""Rule-based tagger and structured parser for government job notices."""

from __future__ import annotations

import re
from datetime import datetime
from typing import Any

VALID_QUALIFICATIONS = ("10th", "12th", "grad", "pg", "tech", "general")
VALID_CATEGORIES = ("vacancy", "admit", "result", "key", "exam_date", "other")
VALID_NOTICE_TYPES = (
    "Corrigendum",
    "Extension",
    "Admit Card",
    "Result",
    "Answer Key",
    "Exam Date",
    "Vacancy",
    "Notice",
)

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
            re.compile(r"\b(?:ophthalmic\s+officer|veterinary|ayurvedic|homoeopathic|horticulture|agriculture|fisheries)\b", re.I),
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
            re.compile(r"\b(?:schedule\s+of\s+(?:exam|computer\s+based|written|preliminary|main|physical|interview|viva|document\s+verification|dv|pst|pet|skill|cbt|cbe))\b", re.I),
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

CATEGORY_TO_NOTICE_TYPE: dict[str, str] = {
    "admit": "Admit Card",
    "result": "Result",
    "key": "Answer Key",
    "exam_date": "Exam Date",
    "vacancy": "Vacancy",
    "other": "Notice",
}

_EXTENSION_RE = re.compile(
    r"\b(?:"
    r"extension\s+of\s+(?:the\s+)?(?:date|dateline|deadline|last\s+date|closing\s+date|time\s*line|submission)"
    r"|dateline\s+extended"
    r"|last\s+date\s+(?:is\s+|has\s+been\s+)?extended"
    r"|deadline\s+(?:is\s+|has\s+been\s+)?extended"
    r"|extended\s+(?:up\s*to|till|to)"
    r")\b",
    re.I,
)

_CORRIGENDUM_RE = re.compile(
    r"\b(?:corrigendum|corrigenda|addendum|erratum|errata|amendment|modification\s+to\s+(?:advertisement|notification))\b",
    re.I,
)

_REF_VALUE_PATTERN = (
    r"(?:\d{1,5}\s+of\s+\d{4}(?:[-–]\d{2,4})?"
    r"|[A-Za-z0-9][A-Za-z0-9/_.-]*\d[A-Za-z0-9/_.-]*)"
)

_LEADING_PREFIX_RE = re.compile(
    r"^\s*(?:"
    r"(?:corrigendum|addendum|erratum|notification|advertisement|advt\.?|notice|letter|memo|circular|office\s+memorandum|o\.m\.?|file)\s*"
    r"(?:no\.?|number|#)\s*[:.\-]?\s*"
    + _REF_VALUE_PATTERN
    + r"(?:\s*(?:dated|dt\.?)\s*[:\-–—]?\s*\d{1,2}[./-]\d{1,2}[./-]\d{2,4})?"
    r"|(?:corrigendum|addendum|erratum|notification|advertisement|advt\.?)\s*(?:dated|dt\.?)\s*[:\-–—]?\s*\d{1,2}[./-]\d{1,2}[./-]\d{2,4}"
    r"|(?:dated|dt\.?)\s*[:\-–—]?\s*\d{1,2}[./-]\d{1,2}[./-]\d{2,4}"
    r")\s*[:\-–—|,/]*\s*",
    re.I,
)

_REF_EXTRACT_RE = re.compile(
    r"(?:corrigendum|addendum|erratum|notification|advertisement|advt\.?|notice|letter|memo|circular|file)\s*"
    r"(?:no\.?|number|#)\s*[:.\-]?\s*"
    r"(?P<ref>" + _REF_VALUE_PATTERN + r")",
    re.I,
)

_INLINE_PARENS_ADVT_RE = re.compile(
    r"\s*\(\s*(?:advt\.?|advertisement|notification|corrigendum|ref\.?)\s*(?:no\.?|number|#)\s*[:.\-]?\s*"
    + _REF_VALUE_PATTERN
    + r"(?:\s*(?:dated|dt\.?)\s*[:\-–—]?\s*\d{1,2}[./-]\d{1,2}[./-]\d{2,4})?\s*\)",
    re.I,
)

_TRAILING_ADVT_RE = re.compile(
    r"[\s,;:\-–—]+(?:advt\.?|advertisement|notification|ref\.?)\s*(?:no\.?|number|#)\s*[:.\-]?\s*"
    + _REF_VALUE_PATTERN
    + r"(?:\s*(?:dated|dt\.?)\s*[:\-–—]?\s*\d{1,2}[./-]\d{1,2}[./-]\d{2,4})?\.?\s*$",
    re.I,
)

_MONTH_NAMES: dict[str, int] = {
    "jan": 1,
    "january": 1,
    "feb": 2,
    "february": 2,
    "mar": 3,
    "march": 3,
    "apr": 4,
    "april": 4,
    "may": 5,
    "jun": 6,
    "june": 6,
    "jul": 7,
    "july": 7,
    "aug": 8,
    "august": 8,
    "sep": 9,
    "sept": 9,
    "september": 9,
    "oct": 10,
    "october": 10,
    "nov": 11,
    "november": 11,
    "dec": 12,
    "december": 12,
}

_DATE_TOKEN_PATTERN = (
    r"(?P<iso>\d{4}-\d{2}-\d{2})"
    r"|(?P<dmy>\d{1,2}[./-]\d{1,2}[./-]\d{4})"
    r"|(?P<dmony>\d{1,2}(?:st|nd|rd|th)?\s+(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t|tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\s*,?\s*\d{4})"
    r"|(?P<mondy>(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t|tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\s+\d{1,2}(?:st|nd|rd|th)?\s*,?\s*\d{4})"
)

_DEADLINE_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(
        r"\b(?:last\s+date|closing\s+date|deadline|dateline)\b"
        r"(?:[^.;]{0,55}?)"
        r"(?:\b(?:is|to|till|up\s*to|upto|on|by|before|extended\s+(?:up\s*to|upto|till|to))\b|[:\-–—])\s*"
        r"(?:" + _DATE_TOKEN_PATTERN + r")",
        re.I,
    ),
    re.compile(
        r"\b(?:extended|available|open|apply(?:\s+online)?)\s+(?:up\s*to|upto|till|until|by|before|to)\s*"
        r"(?:" + _DATE_TOKEN_PATTERN + r")",
        re.I,
    ),
    re.compile(
        r"\b(?:exam(?:ination)?|written\s+test|skill\s+test|practical(?:\s+skill)?\s+test|"
        r"interview|viva[\s-]*voce|document\s+verification|dv|cbt|cbe)\b"
        r"(?:\s+(?:date|will\s+be\s+held\s+on|to\s+be\s+held\s+on|is\s+scheduled\s+(?:on|for)|scheduled\s+(?:on|for)|on|dated?))\s*[:\-–—]?\s*"
        r"(?:" + _DATE_TOKEN_PATTERN + r")",
        re.I,
    ),
)

_PRESERVE_ACRONYMS: dict[str, str] = {
    "ssc": "SSC",
    "opsc": "OPSC",
    "ossc": "OSSC",
    "osssc": "OSSSC",
    "upsc": "UPSC",
    "rrb": "RRB",
    "ibps": "IBPS",
    "bpsc": "BPSC",
    "uppsc": "UPPSC",
    "mpsc": "MPSC",
    "cgl": "CGL",
    "cglre": "CGLRE",
    "chsl": "CHSL",
    "cpglre": "CPGLRE",
    "mts": "MTS",
    "cre": "CRE",
    "cbic": "CBIC",
    "cbn": "CBN",
    "capf": "CAPF",
    "capfs": "CAPFs",
    "cbe": "CBE",
    "cbt": "CBT",
    "cbre": "CBRE",
    "cgept": "CGEPT",
    "dv": "DV",
    "frta": "FRTA",
    "apar": "APAR",
    "apars": "APARs",
    "gd": "GD",
    "si": "SI",
    "aso": "ASO",
    "jsa": "JSA",
    "ldc": "LDC",
    "udc": "UDC",
    "ssa": "SSA",
    "deo": "DEO",
    "ari": "ARI",
    "sfs": "SFS",
    "vaw": "VAW",
    "ri": "RI",
    "icds": "ICDS",
    "oas": "OAS",
    "ocs": "OCS",
    "pgt": "PGT",
    "tgt": "TGT",
    "ato": "ATO",
    "iti": "ITI",
    "je": "JE",
    "ae": "AE",
    "aee": "AEE",
    "pwd": "PwD",
    "sc": "SC",
    "st": "ST",
    "obc": "OBC",
    "ews": "EWS",
    "sebc": "SEBC",
    "ur": "UR",
    "iie": "IIE",
    "anm": "ANM",
    "gnm": "GNM",
    "hod": "HoD",
    "hods": "HoDs",
    "pdf": "PDF",
    "pst": "PST",
    "pet": "PET",
    "ms": "MS",
    "om": "OM",
    "no": "No",
    "nos": "Nos",
    "i": "I",
    "ii": "II",
    "iii": "III",
    "iv": "IV",
    "v": "V",
    "vi": "VI",
    "vii": "VII",
    "viii": "VIII",
    "ix": "IX",
    "x": "X",
}

_MINOR_WORDS = frozenset(
    {
        "a",
        "an",
        "and",
        "as",
        "at",
        "by",
        "for",
        "from",
        "in",
        "into",
        "of",
        "on",
        "or",
        "the",
        "to",
        "under",
        "via",
        "with",
    }
)


def _strip_ref_trailing_punct(value: str) -> str:
    cleaned = value.strip().rstrip(".,;:-–—/")
    # Trim unmatched trailing ')'
    while cleaned.endswith(")") and cleaned.count(")") > cleaned.count("("):
        cleaned = cleaned[:-1].rstrip()
    return cleaned


def extract_ref_number(title: str) -> str | None:
    """Extract reference/advertisement/corrigendum number from a notice title."""
    if not title:
        return None
    normalized = re.sub(r"\s+", " ", title).strip()
    match = _REF_EXTRACT_RE.search(normalized)
    if not match:
        return None
    ref = _strip_ref_trailing_punct(match.group("ref"))
    if not ref or not any(ch.isdigit() for ch in ref):
        return None
    return ref


def _parse_matched_date(match: re.Match[str]) -> str | None:
    iso_val = match.group("iso")
    if iso_val:
        try:
            dt = datetime.strptime(iso_val, "%Y-%m-%d")
            return dt.strftime("%Y-%m-%d")
        except ValueError:
            return None

    dmy_val = match.group("dmy")
    if dmy_val:
        parts = re.split(r"[./-]", dmy_val)
        if len(parts) == 3:
            day, month, year = int(parts[0]), int(parts[1]), int(parts[2])
            try:
                return datetime(year, month, day).strftime("%Y-%m-%d")
            except ValueError:
                return None

    dmony_val = match.group("dmony")
    if dmony_val:
        m = re.match(r"(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+)\s*,?\s*(\d{4})", dmony_val)
        if m:
            day, mon_name, year = int(m.group(1)), m.group(2).lower(), int(m.group(3))
            month = _MONTH_NAMES.get(mon_name)
            if month:
                try:
                    return datetime(year, month, day).strftime("%Y-%m-%d")
                except ValueError:
                    return None

    mondy_val = match.group("mondy")
    if mondy_val:
        m = re.match(r"([A-Za-z]+)\s+(\d{1,2})(?:st|nd|rd|th)?\s*,?\s*(\d{4})", mondy_val)
        if m:
            mon_name, day, year = m.group(1).lower(), int(m.group(2)), int(m.group(3))
            month = _MONTH_NAMES.get(mon_name)
            if month:
                try:
                    return datetime(year, month, day).strftime("%Y-%m-%d")
                except ValueError:
                    return None

    return None


def _strip_leading_prefixes(text: str) -> str:
    current = text
    for _ in range(3):
        match = _LEADING_PREFIX_RE.match(current)
        if not match:
            break
        remainder = current[match.end() :].strip()
        if not remainder:
            break
        current = remainder
    return current


def extract_deadline_date(text: str) -> str | None:
    """Extract explicit closing/last/exam date (YYYY-MM-DD), ignoring header issue dates."""
    if not text:
        return None
    normalized = re.sub(r"\s+", " ", text).strip()
    # Remove leading issuance prefix (e.g., "Notification No. ... dated - 14.12.2026 -")
    body = _strip_leading_prefixes(normalized)
    # Also ignore trailing "Advt No. ... Dated: 30.12.2025" reference clauses.
    body = _TRAILING_ADVT_RE.sub("", body)
    body = _INLINE_PARENS_ADVT_RE.sub("", body)

    for pattern in _DEADLINE_PATTERNS:
        match = pattern.search(body)
        if match:
            parsed = _parse_matched_date(match)
            if parsed:
                return parsed
    return None


def _smart_case_word(word: str, *, force_cap: bool, followed_by_dot: bool = False, in_hyphen: bool = False) -> str:
    if not word:
        return word
    lower = word.lower()
    if lower in _PRESERVE_ACRONYMS:
        if lower == "no":
            return "No" if (force_cap or followed_by_dot) else "no"
        return _PRESERVE_ACRONYMS[lower]
    if not force_cap and not in_hyphen and lower in _MINOR_WORDS:
        return lower
    # Preserve dotted abbreviations like B.Tech / Ph.D
    if "." in word and len(word) <= 8:
        parts = word.split(".")
        return ".".join(_smart_case_word(p, force_cap=True) if p else "" for p in parts)
    return lower[0].upper() + lower[1:]


def _title_case_segment(segment: str) -> str:
    # Split preserving delimiters (whitespace, punctuation, slashes, hyphens, parens)
    tokens = re.split(r"([ \t/()\[\]{}:,;.\-–—&]+)", segment)
    out: list[str] = []
    next_force_cap = True
    for i, tok in enumerate(tokens):
        if not tok:
            continue
        if re.fullmatch(r"[ \t/()\[\]{}:,;.\-–—&]+", tok):
            out.append(tok)
            if any(ch in tok for ch in ":(/–—") or tok.strip() in {"-", ":"}:
                next_force_cap = True
            continue
        if any(ch.isalpha() for ch in tok):
            next_tok = tokens[i + 1] if i + 1 < len(tokens) else ""
            prev_tok = tokens[i - 1] if i - 1 >= 0 else ""
            followed_by_dot = next_tok.startswith(".")
            in_hyphen = (next_tok == "-") or (prev_tok == "-")
            out.append(
                _smart_case_word(
                    tok,
                    force_cap=next_force_cap,
                    followed_by_dot=followed_by_dot,
                    in_hyphen=in_hyphen,
                )
            )
            next_force_cap = False
        else:
            out.append(tok)
            next_force_cap = False
    return "".join(out)


def _is_shouting(text: str) -> bool:
    letters = [ch for ch in text if ch.isalpha()]
    if len(letters) < 12:
        return False
    upper_count = sum(1 for ch in letters if ch.isupper())
    return (upper_count / len(letters)) >= 0.78


def _normalize_casing(text: str) -> str:
    if _is_shouting(text):
        return _title_case_segment(text)

    # Also normalize long ALL-CAPS clauses after ":" or " - " (common in SSC titles).
    parts = re.split(r"(:\s+|\s+[-–—]\s+)", text)
    normalized_parts: list[str] = []
    for part in parts:
        if re.fullmatch(r"(:\s+|\s+[-–—]\s+)", part):
            normalized_parts.append(part)
        elif _is_shouting(part):
            normalized_parts.append(_title_case_segment(part))
        else:
            normalized_parts.append(part)
    return "".join(normalized_parts)


def clean_notice_title(raw_title: str) -> str:
    """Produce a concise, human-readable headline from raw bureaucratic portal titles."""
    if not raw_title:
        return ""

    text = re.sub(r"\s+", " ", raw_title).strip()
    # Normalize repeated ASCII dashes used as separators on OSSSC.
    text = re.sub(r"\s*-{2,}\s*", " - ", text)
    # Normalize spaced colons and tight hyphen joins like "List-V- List".
    text = re.sub(r"\s*:\s*", ": ", text)
    text = re.sub(r"\s+([,;])", r"\1", text)
    text = re.sub(r"\(\s+", "(", text)
    text = re.sub(r"\s+\)", ")", text)
    # Tighten/normalize "]- Text" and "Word- Text" separators.
    text = re.sub(r"([A-Za-z0-9)\]])-\s+([A-Za-z])", r"\1 - \2", text)
    text = re.sub(r"\s+-\s*", " - ", text)

    fallback = text

    stripped = _strip_leading_prefixes(text)
    if len(stripped) >= 8:
        text = stripped

    # Remove redundant inline "(Advt. No. ...)" and trailing "Advt No. ... Dated: ..."
    candidate = _INLINE_PARENS_ADVT_RE.sub("", text)
    candidate = _TRAILING_ADVT_RE.sub("", candidate)
    candidate = re.sub(r"\s+", " ", candidate).strip()
    candidate = re.sub(r"\s*[-–—:,]+\s*$", "", candidate).strip()
    candidate = re.sub(r"^\s*[-–—:,]+\s*", "", candidate).strip()
    if len(candidate) >= 12:
        text = candidate

    # Final punctuation/whitespace polish
    text = re.sub(r"\s+", " ", text).strip()
    text = re.sub(r"\s*:\s*", ": ", text)
    text = re.sub(r"\s+[-–—]\s+", " - ", text)
    text = re.sub(r"\.$", "", text).strip()

    if not text:
        text = fallback

    return _normalize_casing(text)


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


def classify_notice_type(text: str, category: str) -> tuple[str, bool]:
    """Return (notice_type, is_corrigendum) for structured display."""
    if _EXTENSION_RE.search(text):
        return "Extension", True
    if _CORRIGENDUM_RE.search(text):
        return "Corrigendum", True
    return CATEGORY_TO_NOTICE_TYPE.get(category, "Notice"), False


def classify_notice(
    title: str,
    board: str,
    region: str = "",
    source_section: str = "",
    extra: str = "",
) -> dict[str, Any]:
    """Classify and enrich a government job notice with structured display fields."""
    norm_board = board.strip().lower()
    resolved_region = region.strip().lower() or BOARD_REGION_MAP.get(norm_board, "central")
    combined_text = f"{title} {extra}".strip()

    primary_qual, matched_quals = classify_qualification(combined_text)
    category = classify_category(combined_text, source_section=source_section)
    notice_type, is_corrigendum = classify_notice_type(combined_text, category)
    clean_title = clean_notice_title(title)
    ref_number = extract_ref_number(title) or (extract_ref_number(extra) if extra else None)
    deadline_date = extract_deadline_date(combined_text)

    return {
        "region": resolved_region,
        "board": norm_board,
        "qualification": primary_qual,
        "qualifications": matched_quals,
        "category": category,
        "clean_title": clean_title,
        "ref_number": ref_number,
        "notice_type": notice_type,
        "is_corrigendum": is_corrigendum,
        "deadline_date": deadline_date,
    }
