"""Chats as one JSON file each, loaded into memory at startup. Single process only."""

import logging
import os
import secrets
import time
from pathlib import Path
from typing import Literal

from pydantic import BaseModel, ValidationError

log = logging.getLogger("halo")


class Message(BaseModel):
    role: Literal["user", "assistant"]
    content: str
    # User messages only:
    id: str | None = None  # request id made by the watch
    question: str | None = None  # tidied question, shown on the watch


class Chat(BaseModel):
    id: str
    title: str
    updated: float
    messages: list[Message]  # always user, assistant, user, assistant...


def _write(path: Path, text: str) -> None:
    """Replace the file in one step so a crash cannot leave half a file."""
    tmp = path.with_suffix(".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)


class Store:
    def __init__(self, root: Path):
        self._dir = root / "chats"
        self._dir.mkdir(parents=True, exist_ok=True)
        self.chats: dict[str, Chat] = {}
        for path in self._dir.glob("*.json"):
            try:
                chat = Chat.model_validate_json(path.read_text(encoding="utf-8"))
                self.chats[chat.id] = chat
            except (ValidationError, UnicodeDecodeError) as e:
                log.warning("Skipping unreadable chat %s: %s", path.name, e)

    def recent(self, n: int) -> list[Chat]:
        return sorted(self.chats.values(), key=lambda c: c.updated, reverse=True)[:n]

    def find_request(self, request_id: str) -> tuple[Chat, int] | None:
        """The chat and which turn, from 1, has this request id."""
        for chat in self.chats.values():
            for i, message in enumerate(chat.messages):
                if message.id == request_id:
                    return chat, i // 2 + 1
        return None

    def add(self, chat_id: str | None, title: str, user: Message, assistant: Message) -> Chat:
        old = self.chats.get(chat_id) if chat_id else None
        chat = Chat(
            id=old.id if old else secrets.token_hex(4),
            title=old.title if old else title,
            updated=time.time(),
            messages=[*(old.messages if old else []), user, assistant],
        )
        _write(self._dir / f"{chat.id}.json", chat.model_dump_json(indent=2, exclude_none=True))
        self.chats[chat.id] = chat
        return chat
