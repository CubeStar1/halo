# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy", "pillow"]
# ///
"""Draw the logo and the app icon: uv run tools/make_art.py"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "watch/resources"

# Colours along the light, from the bright end (0) to the faint end (1).
SUNRISE = [(0, "FFF0C2"), (0.1, "FFB457"), (0.38, "F2684A"), (0.68, "B8327A"), (1, "2A0A3C")]


def ramp(t: np.ndarray, stops: list[tuple[float, str]]) -> np.ndarray:
    colors = np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for _, c in stops], float)
    return np.stack([np.interp(t, [p for p, _ in stops], colors[:, k]) for k in range(3)], -1)


def polar(size: int, cx: float, cy: float) -> tuple[np.ndarray, np.ndarray]:
    """Distance from a point, and the angle clockwise from the top."""
    y, x = np.mgrid[0:size, 0:size] + 0.5
    return np.hypot(x - cx, y - cy), (np.degrees(np.arctan2(y - cy, x - cx)) + 90) % 360


def on_circle(center: float, radius: float, angle: float) -> tuple[float, float]:
    return center + radius * np.sin(np.radians(angle)), center - radius * np.cos(np.radians(angle))


def disc(size: int, cx: float, cy: float, radius: float) -> np.ndarray:
    return np.clip(radius - polar(size, cx, cy)[0] + 0.5, 0, 1)[..., None]


def image(pixels: np.ndarray) -> Image.Image:
    return Image.fromarray(np.clip(pixels, 0, 255).astype("uint8"))


def bloom(pixels: np.ndarray, *layers: tuple[float, float]) -> np.ndarray:
    """Add a glow: blurred copies, each with a radius and a strength."""
    sharp = image(pixels)
    return pixels + sum(k * np.asarray(sharp.filter(ImageFilter.GaussianBlur(r)), float) for r, k in layers)


def logo(size: int) -> Image.Image:
    """Two arcs circling each other, on black."""
    n = size * max(1, -(-800 // size))
    u, center = n / 100, n / 2
    r, a = polar(n, center, center)
    out = np.zeros((n, n, 3))
    for radius, start, shift in ((32, 25, 0.08), (18.5, 205, 0.205)):
        along = ((start + 235 - a) % 360) / 235
        line = np.clip(3.3 * u - np.abs(r - radius * u) + 0.5, 0, 1) * (along < 1)
        out = np.maximum(out, ramp(along * 0.55 + shift, SUNRISE) * line[..., None])
        for angle, t in ((start, 1), (start + 235, 0)):
            end = disc(n, *on_circle(center, radius * u, angle), 3.3 * u)
            out = np.maximum(out, ramp(np.array(t * 0.55 + shift), SUNRISE) * end)
    out = bloom(out, (1.6 * u, 0.3), (5 * u, 0.4), (12 * u, 0.35))
    return image(out).resize((size, size), Image.Resampling.LANCZOS)


def clear(pixels: Image.Image) -> Image.Image:
    """Turn brightness into opacity, so the glow sits on any dark colour without a black box."""
    rgb = np.asarray(pixels, float)
    alpha = rgb.max(-1, keepdims=True)
    return image(np.concatenate([rgb / np.maximum(alpha, 1) * 255, alpha], -1))


def icon(size: int = 60) -> Image.Image:
    mask = Image.new("L", (size * 8, size * 8))
    ImageDraw.Draw(mask).ellipse((0, 0, size * 8 - 1, size * 8 - 1), fill=255)
    out = logo(size).convert("RGBA")
    out.putalpha(mask.resize((size, size), Image.Resampling.LANCZOS))
    return out


(OUT / "art").mkdir(exist_ok=True)
clear(logo(66)).save(OUT / "art/logo.png", optimize=True)
icon().save(OUT / "launcher_icon.png", optimize=True)
# For the README graphics.
clear(logo(400)).save(ROOT / "docs/images/src/logo.png", optimize=True)
