"""Make model text safe for the watch: plain, Latin only, split into pages."""

import re
import unicodedata

PAGE_CHARS = 300

_REPLACE = str.maketrans({
    "\u2018": "'", "\u2019": "'", "\u201c": '"', "\u201d": '"',
    "\u2010": "-", "\u2011": "-", "\u2012": "-", "\u2013": "-", "\u2014": "-", "\u2212": "-",
    "\u2026": "...", "\u2022": "-", "\u2192": "->", "\u2190": "<-",
    "\u2248": "~", "\u2264": "<=", "\u2265": ">=", "\u2260": "!=",
    # Letters with no plain form in Unicode's own tables
    "\u0142": "l", "\u0141": "L", "\u0111": "d", "\u0110": "D", "\u0131": "i", "\u0153": "oe", "\u0152": "OE",
})


def _strip_markdown(s: str) -> str:
    s = re.sub(r"^\s*```.*$", "", s, flags=re.M)
    s = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", s)
    s = re.sub(r"^\s{0,3}(#{1,6}|>)\s+", "", s, flags=re.M)
    s = re.sub(r"^\s*[*+]\s+", "- ", s, flags=re.M)
    s = s.replace("**", "").replace("`", "")
    # Only paired emphasis, so 2*3*4 and snake_case survive.
    return re.sub(r"(?<![\w*])([*_])(?=\S)([^*_\n]+?)(?<=\S)\1(?![\w*])", r"\2", s)


def _displayable(c: str) -> bool:
    """Whether the watch fonts have it. Keep in step with CHARS in watch/tools/make_fonts.py."""
    return c == "\n" or " " <= c <= "~" or "\u00a1" <= c <= "\u00ff" and c != "\u00ad" or c == "\u20ac"


def clean(s: str) -> str:
    s = unicodedata.normalize("NFC", _strip_markdown(s)).translate(_REPLACE)
    out = []
    for c in s:
        if _displayable(c):
            out.append(c)
        elif c.isspace():
            out.append(" ")
        else:  # e.g. subscript 2 becomes 2 and a with a macron becomes a; emoji and other scripts are dropped
            out.extend(d for d in unicodedata.normalize("NFKD", c) if _displayable(d))
    s = re.sub(r"[ \t]+", " ", "".join(out))
    return re.sub(r"\s*\n\s*", "\n", s).strip()


def one_line(s: str, limit: int) -> str:
    s = " ".join(clean(s).split())
    return s if len(s) <= limit else s[: limit - 3].rstrip() + "..."


def paginate(s: str, size: int = PAGE_CHARS) -> list[str]:
    """Split at the last sentence end that fits, else at a space."""
    pages = []
    while len(s) > size:
        head = s[: size + 1]
        ends = [m.end() for m in re.finditer(r"[.!?][\"')]?(?=\s)|\n", head) if m.end() >= size // 2]
        cut = ends[-1] if ends else head.rfind(" ")
        if cut <= 0:
            cut = size
        pages.append(s[:cut].strip())
        s = s[cut:].strip()
    return [*pages, s] if s or not pages else pages
