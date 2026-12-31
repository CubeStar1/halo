"""Render the README graphics with Edge or Chrome: uv run --with pillow docs/images/src/render.py"""

import subprocess
import tempfile
from pathlib import Path

from PIL import Image

SRC = Path(__file__).resolve().parent
BROWSERS = [
    Path("C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"),
    Path("C:/Program Files/Google/Chrome/Application/chrome.exe"),
]
browser = next(b for b in BROWSERS if b.exists())

for name in ("banner", "tour", "how-it-works"):
    out = SRC.parent / f"{name}.png"
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
        subprocess.run([
            browser, "--headless", "--disable-gpu", "--no-first-run", f"--user-data-dir={profile}", "--hide-scrollbars",
            "--force-device-scale-factor=2", "--window-size=1280,1400", "--default-background-color=00000000",
            "--allow-file-access-from-files", f"--screenshot={out}", (SRC / f"{name}.html").as_uri(),
        ], check=True, capture_output=True, timeout=60)
    image = Image.open(out)
    image = image.crop((0, 0, image.width, image.getbbox()[3]))
    image.save(out, optimize=True)
    print(name, image.size, f"{out.stat().st_size / 1024:.0f} KB")
