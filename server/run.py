"""Start the server: uv run run.py"""

import uvicorn

if __name__ == "__main__":
    uvicorn.run("halo.main:app", port=8000)
