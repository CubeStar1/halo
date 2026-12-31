"""Build Halo.

uv run run.py          build and open in the simulator, using the server on localhost
uv run run.py --watch  build for the real watch, using the address in server_url.txt,
                       or the running ngrok tunnel if there is no such file
"""

import json
import os
import subprocess
import sys
import time
from pathlib import Path
from urllib.request import urlopen

DEVICE = "fr265"
WATCH = Path(__file__).resolve().parent
URL_FILE = WATCH / "server_url.txt"
SDK = Path((Path(os.environ["APPDATA"]) / "Garmin/ConnectIQ/current-sdk.cfg").read_text().strip()) / "bin"


def server_url() -> str:
    """The deployed server if there is one, otherwise the ngrok tunnel."""
    if not URL_FILE.exists():
        return tunnel_url()
    url = URL_FILE.read_text(encoding="utf-8-sig").strip().rstrip("/")
    if not url.startswith("https://"):
        sys.exit(f"{URL_FILE.name} must hold one address that starts with https://")
    return url


def tunnel_url() -> str:
    """Ask the local ngrok program for its public address."""
    try:
        with urlopen("http://127.0.0.1:4040/api/tunnels", timeout=5) as r:
            tunnels = json.load(r)["tunnels"]
    except OSError:
        sys.exit("No server address. Put it in server_url.txt, or start a tunnel: ngrok http 8000")
    for t in tunnels:
        if t["public_url"].startswith("https://") and t["config"]["addr"].endswith(":8000"):
            return t["public_url"]
    sys.exit("ngrok is running, but not for port 8000. Start it with: ngrok http 8000")


def build(url: str, name: str, *flags: str) -> Path:
    if not (WATCH / "source/Secrets.mc").exists():
        sys.exit("Copy Secrets.example.txt to source/Secrets.mc and fill it in first.")
    (WATCH / "source/ServerUrl.mc").write_text(
        f'// Written by run.py on every build.\nmodule ServerUrl {{\n    const BASE = "{url}";\n}}\n'
    )
    prg = WATCH / "bin" / name
    prg.parent.mkdir(exist_ok=True)
    result = subprocess.run([
        "java", "-jar", SDK / "monkeybrains.jar", "-f", WATCH / "monkey.jungle", "-d", DEVICE,
        "-o", prg, "-y", WATCH.parent / "developer_key", "-w", "-l", "3", *flags,
    ])
    if result.returncode:
        sys.exit(result.returncode)
    return prg


def simulate(prg: Path) -> None:
    running = subprocess.run(["tasklist", "/fi", "imagename eq simulator.exe"], capture_output=True, text=True).stdout
    if "simulator.exe" not in running:
        subprocess.Popen([SDK / "simulator.exe"])
        time.sleep(5)
    print("Running in the simulator. Ctrl+C to stop.")
    try:
        subprocess.run(["cmd", "/c", SDK / "monkeydo.bat", prg, DEVICE])
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    if "--watch" in sys.argv:
        url = server_url()
        prg = build(url, "halo-watch.prg", "-r")
        print(f"Uses {url}\nCopy {prg} to GARMIN/APPS on the watch.")
    else:
        simulate(build("http://localhost:8000", "halo.prg"))
