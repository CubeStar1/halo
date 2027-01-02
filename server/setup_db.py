"""Create Halo's tables in Turso: uv run --env-file <file> setup_db.py

The file needs TURSO_DATABASE_URL and TURSO_AUTH_TOKEN. Safe to run again.
The SQLite file used on this PC gets its tables by itself.
"""

import asyncio
import os

from halo.config import get_settings
from halo.db import SCHEMA, Turso, open_database


async def main() -> None:
    # Not used here, and blank in the file from Vercel, which hides sensitive values.
    os.environ["WATCH_TOKEN"] = "unused"
    db = open_database(get_settings())
    if not isinstance(db, Turso):
        raise SystemExit("TURSO_DATABASE_URL is not set")
    await db.batch([(sql, ()) for sql in SCHEMA.split(";") if sql.strip()])
    rows = await db.batch([("SELECT name FROM sqlite_schema WHERE type = 'table' ORDER BY name", ())])
    print("Tables:", ", ".join(r["name"] for r in rows[0]))


asyncio.run(main())
