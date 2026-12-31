"""Chats and requests in D1. The tables are in migrations/."""

import secrets
import time
from typing import Any, Literal, Protocol

from pydantic import BaseModel

STALE = 45  # seconds after which a running job must have died
KEEP_JOBS = 86400

Row = dict[str, Any]


class Database(Protocol):
    async def batch(self, statements: list[tuple[str, tuple]]) -> list[list[Row]]:
        """Run the statements in one transaction and return each one's rows."""


class D1:
    def __init__(self, binding: Any):
        self._db = binding

    async def batch(self, statements: list[tuple[str, tuple]]) -> list[list[Row]]:
        results = await self._db.batch([self._db.prepare(sql).bind(*args) for sql, args in statements])
        return [r["results"] for r in results]


class Message(BaseModel):
    role: Literal["user", "assistant"]
    content: str


class Turn(BaseModel):
    """One question and its answer. `turn` counts from 1."""

    chat: str
    title: str
    question: str
    reply: str
    turn: int
    turns: int


class Job(BaseModel):
    state: Literal["running", "done", "failed"]
    chat_id: str | None = None
    turn: int | None = None
    status: int | None = None
    code: str | None = None
    message: str | None = None


class Store:
    def __init__(self, db: Database):
        self._db = db

    async def _rows(self, sql: str, *args: Any) -> list[Row]:
        return (await self._db.batch([(sql, args)]))[0]

    async def recent(self, n: int) -> list[Row]:
        return await self._rows("SELECT id, title FROM chats ORDER BY updated DESC LIMIT ?", n)

    async def turns(self, chat_id: str) -> int:
        """How many turns the chat has. 0 if there is no such chat."""
        rows = await self._rows("SELECT COUNT(*) / 2 AS n FROM messages WHERE chat_id = ?", chat_id)
        return rows[0]["n"]

    async def turn(self, chat_id: str, turn: int) -> Turn | None:
        rows = await self._rows(
            """
            SELECT c.id AS chat, c.title, u.question, a.content AS reply, a.pos / 2 AS turn,
                   (SELECT COUNT(*) / 2 FROM messages WHERE chat_id = c.id) AS turns
            FROM chats c
            JOIN messages u ON u.chat_id = c.id AND u.pos = 2 * ?2 - 1
            JOIN messages a ON a.chat_id = c.id AND a.pos = 2 * ?2
            WHERE c.id = ?1
            """,
            chat_id, turn,
        )
        return Turn(**rows[0]) if rows else None

    async def history(self, chat_id: str, upto: int, limit: int) -> list[Message]:
        """The last `limit` messages of the chat, ending with turn `upto`."""
        rows = await self._rows(
            "SELECT role, content FROM messages WHERE chat_id = ? AND pos <= ? ORDER BY pos DESC LIMIT ?",
            chat_id, 2 * upto, limit,
        )
        return [Message(**r) for r in reversed(rows)]

    async def claim(self, job_id: str) -> bool:
        """Start a job. False if this request is already running or done."""
        now = time.time()
        _, claimed = await self._db.batch([
            ("DELETE FROM jobs WHERE started < ?", (now - KEEP_JOBS,)),
            (
                """
                INSERT INTO jobs (id, state, started) VALUES (?1, 'running', ?2)
                ON CONFLICT (id) DO UPDATE SET state = 'running', started = ?2
                WHERE state = 'failed' OR (state = 'running' AND started < ?3)
                RETURNING id
                """,
                (job_id, now, now - STALE),
            ),
        ])
        return bool(claimed)

    async def job(self, job_id: str) -> Job | None:
        rows = await self._rows(
            """
            SELECT CASE WHEN state = 'running' AND started < ?2 THEN 'failed' ELSE state END AS state,
                   chat_id, turn, status, code, message
            FROM jobs WHERE id = ?1
            """,
            job_id, time.time() - STALE,
        )
        return Job(**rows[0]) if rows else None

    async def fail(self, job_id: str, status: int, code: str, message: str) -> None:
        await self._rows(
            "UPDATE jobs SET state = 'failed', status = ?, code = ?, message = ? WHERE id = ?",
            status, code, message, job_id,
        )

    async def finish(
        self, job_id: str, chat_id: str | None, title: str, prompt: str, question: str, reply: str
    ) -> None:
        """Save the turn and mark the job done, all or nothing. The title is only for a new chat."""
        chat_id = chat_id or secrets.token_hex(4)
        add = """
            INSERT INTO messages (chat_id, pos, role, content, question)
            SELECT ?1, COALESCE(MAX(pos), 0) + 1, {} FROM messages WHERE chat_id = ?1
        """
        await self._db.batch([
            (
                "INSERT INTO chats (id, title, updated) VALUES (?, ?, ?) "
                "ON CONFLICT (id) DO UPDATE SET updated = excluded.updated",
                (chat_id, title, time.time()),
            ),
            (add.format("'user', ?2, ?3"), (chat_id, prompt, question)),
            (add.format("'assistant', ?2, NULL"), (chat_id, reply)),
            (
                "UPDATE jobs SET state = 'done', chat_id = ?1, "
                "turn = (SELECT MAX(pos) / 2 FROM messages WHERE chat_id = ?1) WHERE id = ?2",
                (chat_id, job_id),
            ),
        ])
