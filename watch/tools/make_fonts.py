# /// script
# requires-python = ">=3.12"
# dependencies = ["pillow"]
# ///
"""Turn the TTFs in design/fonts into Garmin bitmap fonts: uv run tools/make_fonts.py"""

import string
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "watch/resources/fonts"

# Keep in step with _displayable() in server/src/halo/text.py.
CHARS = "".join(chr(c) for c in range(32, 127)) + "".join(chr(c) for c in range(0xA1, 0x100) if c != 0xAD) + "\u20ac\u2026"
LETTERS = string.ascii_letters + " '"

FONTS = [
    # name, file, size in pixels, characters
    ("serif48", "Newsreader-Regular", 48, LETTERS),
    ("serif44", "Newsreader-Regular", 44, LETTERS),
    ("serif35", "Newsreader-Regular", 35, LETTERS),
    ("semibold28", "Inter-SemiBold", 28, CHARS),
    ("mono25", "JetBrainsMono-Regular", 25, CHARS),
    ("mono22", "JetBrainsMono-Regular", 22, CHARS),
    ("medium44", "Inter-Medium", 44, string.ascii_lowercase),
    ("medium38", "Inter-Medium", 38, LETTERS),
    ("medium30", "Inter-Medium", 30, CHARS),
    ("regular28", "Inter-Regular", 28, CHARS),
    ("regular25", "Inter-Regular", 25, CHARS),
    ("glance_serif", "Newsreader-Regular", 34, "Ask anything"),
    ("regular23", "Inter-Regular", 23, CHARS),
]
WIDTH = 512


def make(name: str, file: str, size: int, chars: str) -> None:
    font = ImageFont.truetype(ROOT / f"design/fonts/{file}.ttf", size, layout_engine=ImageFont.Layout.BASIC)
    ascent, descent = font.getmetrics()
    glyphs, x, y, row = [], 1, 1, 0
    for c in sorted(set(chars)):
        left, top, right, bottom = font.getbbox(c)
        w, h = max(right - left, 0), max(bottom - top, 0)
        if x + w + 1 > WIDTH:
            x, y, row = 1, y + row + 1, 0
        glyphs.append((c, x, y, w, h, left, top, round(font.getlength(c))))
        x, row = x + w + 1, max(row, h)
    height = y + row + 1
    img = Image.new("L", (WIDTH, height), 0)
    draw = ImageDraw.Draw(img)
    for c, x, y, _, _, left, top, _ in glyphs:
        draw.text((x - left, y - top), c, font=font, fill=255)
    img.save(OUT / f"{name}.png", optimize=True)
    lines = [
        f'info face="{name}" size={size} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0',
        f"common lineHeight={ascent + descent} base={ascent} scaleW={WIDTH} scaleH={height} pages=1 packed=0 alphaChnl=0 redChnl=0 greenChnl=0 blueChnl=0",
        f'page id=0 file="{name}.png"',
        f"chars count={len(glyphs)}",
        *(f"char id={ord(c)} x={x} y={y} width={w} height={h} xoffset={l} yoffset={t} xadvance={a} page=0 chnl=15"
          for c, x, y, w, h, l, t, a in glyphs),
    ]
    (OUT / f"{name}.fnt").write_text("\n".join(lines) + "\n", newline="\n")
    print(f"{name}: {len(glyphs)} glyphs, line height {ascent + descent}")


for spec in FONTS:
    make(*spec)
