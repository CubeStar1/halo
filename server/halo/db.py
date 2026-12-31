"""The two databases Halo can use: Turso when deployed, a SQLite file on a PC."""

import sqlite3
from pathlib import Path
from typing import Any, Protocol

import httpx

from .config import SERVER_DIR, Settings

SCHEMA = (SERVER_DIR / "schema.sql").read_text(encoding="utf-8")

Row = dict[str, Any]
Statement = tuple[str, tuple]


class Database(Protocol):
    async def batch(self, statements: list[Statement]) -> list[list[Row]]:
        """Run the statements in one transaction and return each one's rows."""


class Sqlite:
    def __init__(self, path: Path | str):
        self._db = sqlite3.connect(path, check_same_thread=False)
        self._db.row_factory = sqlite3.Row
        self._db.executescript(SCHEMA)

    async def batch(self, statements: list[Statement]) -> list[list[Row]]:
        with self._db:
            return [[dict(r) for r in self._db.execute(sql, args).fetchall()] for sql, args in statements]


class TursoError(Exception):
    pass


class Turso:
    """Talks to Turso over HTTP: https://docs.turso.tech/sdk/http/reference"""

    def __init__(self, url: str, token: str, transport: httpx.AsyncBaseTransport | None = None):
        self._http = httpx.AsyncClient(
            base_url="https://" + url.split("://", 1)[-1],
            headers={"Authorization": f"Bearer {token}"},
            timeout=10,
            transport=transport,
        )

    async def batch(self, statements: list[Statement]) -> list[list[Row]]:
        # Each step runs only if the one before it worked, so COMMIT needs them all.
        sql = [("BEGIN IMMEDIATE", ()), *statements, ("COMMIT", ())]
        steps = [
            {"stmt": {"sql": s, "args": [_encode(a) for a in args]}, "condition": {"type": "ok", "step": i - 1} if i else None}
            for i, (s, args) in enumerate(sql)
        ]
        failed = {"type": "not", "cond": {"type": "ok", "step": len(sql) - 1}}
        steps.append({"stmt": {"sql": "ROLLBACK"}, "condition": failed})
        response = await self._http.post(
            "/v2/pipeline", json={"requests": [{"type": "batch", "batch": {"steps": steps}}, {"type": "close"}]}
        )
        response.raise_for_status()
        answer = response.json()["results"][0]
        if answer["type"] == "error":
            raise TursoError(answer["error"]["message"])
        result = answer["response"]["result"]
        if error := next((e for e in result["step_errors"] if e), None):
            raise TursoError(error["message"])
        return [
            [{c["name"]: _decode(v) for c, v in zip(step["cols"], row)} for row in step["rows"]]
            for step in result["step_results"][1:-2]
        ]


def _encode(value: Any) -> dict:
    match value:
        case None:
            return {"type": "null"}
        case int():
            return {"type": "integer", "value": str(value)}
        case float():
            return {"type": "float", "value": value}
        case _:
            return {"type": "text", "value": value}


def _decode(value: dict) -> Any:
    return int(value["value"]) if value["type"] == "integer" else value.get("value")


def open_database(settings: Settings) -> Database:
    if settings.turso_database_url:
        return Turso(settings.turso_database_url, settings.turso_auth_token.get_secret_value())
    folder = SERVER_DIR / "data"
    folder.mkdir(exist_ok=True)
    return Sqlite(folder / "halo.db")
