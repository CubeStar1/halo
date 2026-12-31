"""Start the server on this PC: uv run run.py"""

import uvicorn

if __name__ == "__main__":
    uvicorn.run("app:app", port=8000)
