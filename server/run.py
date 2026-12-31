"""Start the server on this PC: uv run run.py"""

import subprocess
import sys

DEV = ["pywrangler", "dev", "--port", "8000"]
MIGRATE = ["pywrangler", "d1", "migrations", "apply", "halo", "--local"]

if __name__ == "__main__":
    try:
        sys.exit(subprocess.run(MIGRATE).returncode or subprocess.run(DEV).returncode)
    except KeyboardInterrupt:
        pass
