"""Make model text safe for the watch: Latin only, simple markdown, split into pages."""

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


def _to_displayable(s: str) -> str:
    out = []
    for c in unicodedata.normalize("NFC", s).translate(_REPLACE):
        if _displayable(c):
            out.append(c)
        elif c.isspace():
            out.append(" ")
        else:  # e.g. subscript 2 becomes 2 and a with a macron becomes a; emoji and other scripts are dropped
            out.extend(d for d in unicodedata.normalize("NFKD", c) if _displayable(d))
    return "".join(out)


def clean(s: str) -> str:
    """Plain text, for questions and titles."""
    s = re.sub(r"[ \t]+", " ", _to_displayable(_strip_markdown(s)))
    return re.sub(r"\s*\n\s*", "\n", s).strip()


def _clean_line(line: str) -> str:
    """One line outside a code block. Text in backticks is left alone."""
    line = " ".join(line.split())
    if re.fullmatch(r"([-*_] ?){3,}|\|?[ :|-]*-{3,}[ :|-]*\|?", line):
        return ""  # a rule, or the line under a table header
    if line.startswith("|"):
        line = ", ".join(c.strip() for c in line.strip("|").split("|") if c.strip())
    line = re.sub(r"^> ?", "", line)
    prefix = ""
    if m := re.match(r"#{1,6} +", line):
        prefix, line = "# ", line[m.end() :].rstrip("# ").replace("**", "").replace("`", "")
    elif m := re.match(r"[-*+] +", line):
        prefix, line = "- ", line[m.end() :]
    elif m := re.match(r"(\d{1,2})[.)] +", line):
        prefix, line = m[1] + ". ", line[m.end() :]
    if line.count("`") % 2:
        line = " ".join(line.replace("`", "").split())
    parts = re.split(r"(`[^`]+`)", line)
    for i in range(0, len(parts), 2):
        t = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", parts[i]).replace("__", "**")
        parts[i] = re.sub(r"(?<![\w*])([*_])(?=[^\s*_])([^*_]+?)(?<=\S)\1(?![\w*])", r"\2", t)
    if "".join(parts[::2]).count("**") % 2:
        parts[::2] = [t.replace("**", "") for t in parts[::2]]
    line = "".join(parts).strip()
    return prefix + line if line else ""


def _tighten(code: list[str]) -> list[str]:
    """Halve four-space indents, since only about 22 characters fit on a line."""
    indents = [len(line) - len(line.lstrip()) for line in code]
    if any(n % 4 for n in indents):
        return code
    return [line[n // 2 :] for line, n in zip(code, indents)]


def clean_markdown(s: str) -> str:
    """Reduce markdown to what the watch draws: # headings, - and 1. lists, **bold**, `code` and ``` blocks."""
    out: list[str] = []
    code: list[str] | None = None  # lines of the block being read
    for raw in s.expandtabs(2).splitlines():
        if re.match(r"\s*(```|~~~)", raw):
            if code is None:
                code = []
                continue
            if code:
                out += ["```", *_tighten(code), "```"]
            code = None
        elif code is None:
            if line := _clean_line(_to_displayable(raw)):
                out.append(line)
        elif line := _to_displayable(raw).rstrip():
            code.append(line)
    if code:
        out += ["```", *_tighten(code), "```"]
    return "\n".join(out)


def one_line(s: str, limit: int) -> str:
    s = " ".join(clean(s).split())
    return s if len(s) <= limit else s[: limit - 3].rstrip() + "..."


def short_lines(items: list[str], most: int = 3, limit: int = 40) -> list[str]:
    """Suggested questions. Long ones are dropped, since a question cut short could not be sent."""
    lines = (one_line(s, limit + 1) for s in items)
    return list(dict.fromkeys(s for s in lines if 0 < len(s) <= limit))[:most]


def paginate(s: str, size: int = PAGE_CHARS) -> list[str]:
    """Split after the last line or sentence that fits, else after a space. Joining the pages gives s back."""
    pages = []
    while len(s) > size:
        ends = [m.end() for m in re.finditer(r"[.!?][\"')]? |\n", s[:size]) if m.end() >= size // 2]
        cut = ends[-1] if ends else s.rfind(" ", 0, size) + 1
        if cut <= 0:
            cut = size
        pages.append(s[:cut])
        s = s[cut:]
    return [*pages, s] if s or not pages else pages
