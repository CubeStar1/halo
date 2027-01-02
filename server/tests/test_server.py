import asyncio
import json
import sqlite3
import time
from contextlib import contextmanager

import httpx
import pytest
from fastapi.testclient import TestClient
from pydantic_ai.messages import ModelResponse, ToolCallPart
from pydantic_ai.models.function import FunctionModel

from halo.config import Settings
from halo.db import SCHEMA, Sqlite, Turso, TursoError
from halo.llm import make_agent
from halo.main import State, app, get_state
from halo.store import STALE, Store
from halo.text import clean, clean_markdown, paginate, short_lines

AUTH = {"Authorization": "Bearer secret"}


class FakeTurso(httpx.AsyncBaseTransport):
    """Answers like Turso's HTTP API, from an in-memory SQLite database."""

    def __init__(self):
        self.db = sqlite3.connect(":memory:", check_same_thread=False, isolation_level=None)
        self.db.executescript(SCHEMA)

    async def handle_async_request(self, request):
        assert (str(request.url), request.headers["authorization"]) == ("https://x.turso.io/v2/pipeline", "Bearer t")
        results, errors = [], []

        def met(c):
            return not met(c["cond"]) if c["type"] == "not" else results[c["step"]] is not None

        def value(v):
            kinds = {int: "integer", float: "float", str: "text", type(None): "null"}
            return {"type": kinds[type(v)], "value": str(v) if type(v) is int else v}

        for step in json.loads(request.content)["requests"][0]["batch"]["steps"]:
            result = error = None
            if not step["condition"] or met(step["condition"]):
                args = [int(a["value"]) if a["type"] == "integer" else a.get("value") for a in step["stmt"].get("args", [])]
                try:
                    done = self.db.execute(step["stmt"]["sql"], args)
                    rows = [[value(v) for v in r] for r in done.fetchall()]
                    result = {"cols": [{"name": c[0]} for c in done.description or []], "rows": rows}
                except sqlite3.Error as e:
                    error = {"message": str(e)}
            results.append(result)
            errors.append(error)
        batch = {"type": "batch", "result": {"step_results": results, "step_errors": errors}}
        return httpx.Response(200, json={"results": [{"type": "ok", "response": batch}, {"type": "ok"}]})


class Fake:
    """A model that returns set replies and records what it was sent."""

    def __init__(self):
        self.calls, self.delay, self.error = [], 0.0, None
        self.reply = {"q": "Why is the sky blue?", "title": "Blue sky", "body": "Air scatters blue light.",
                      "suggestions": ["Why red at sunset?", "Is space **black**?"]}

    async def __call__(self, messages, info):
        self.calls.append(messages)
        await asyncio.sleep(self.delay)
        if self.error:
            raise self.error
        return ModelResponse(parts=[ToolCallPart(info.output_tools[0].name, self.reply)])


@pytest.fixture
def fake():
    return Fake()


@pytest.fixture(params=["sqlite", "turso"])
def db(request):
    return Sqlite(":memory:") if request.param == "sqlite" else Turso("libsql://x.turso.io", "t", FakeTurso())


@pytest.fixture
def client(fake, db):
    with start(fake, db) as c:
        yield c


@contextmanager
def start(fake, db, **kw):
    settings = Settings(watch_token="secret", model="test", **{"reply_wait": 0.5, "model_timeout": 2, **kw})
    state = State(settings, Store(db), make_agent(FunctionModel(fake)))
    app.dependency_overrides[get_state] = lambda: state
    with TestClient(app, headers=AUTH) as c:
        yield c


def query(db, sql, *args):
    return [tuple(r.values()) for r in asyncio.run(db.batch([(sql, args)]))[0]]


def ask(client, id="r-1", **kw):
    return client.post("/v1/ask", json={"id": id, "text": "why is sky blu", **kw})


def test_ask_saves_a_chat_that_survives_a_restart(client, fake, db):
    r = ask(client)
    assert r.status_code == 200
    got = r.json()
    assert got == {"chat": got["chat"], "title": "Blue sky", "q": "Why is the sky blue?",
                   "body": "Air scatters blue light.", "page": 1, "pages": 1, "turn": 1, "turns": 1,
                   "suggestions": ["Why red at sunset?", "Is space black?"]}
    with start(fake, db) as again:
        assert again.get("/v1/chats").json() == {"chats": [{"id": got["chat"], "title": "Blue sky"}]}
        assert again.get(f"/v1/chats/{got['chat']}").json() == got
        assert ask(again).json() == got  # same id after a restart
    assert len(fake.calls) == 1


@pytest.mark.parametrize("header", ["", "Bearer wrong", "Bearer s\u00e9cret", "secret"])
def test_wrong_token(client, header):
    r = client.get("/v1/chats", headers={"Authorization": header.encode()})
    assert (r.status_code, r.json()["error"]) == (401, "auth")


def test_slow_answer_becomes_a_job_and_resend_joins_it(client, fake):
    fake.delay = 1
    first = ask(client)
    assert first.status_code == 202
    job = first.json()["job"]
    assert ask(client).json().get("job", job) == job
    for _ in range(30):
        r = client.get(f"/v1/jobs/{job}")
        if r.status_code == 200:
            break
        client.portal.call(asyncio.sleep, 0.1)
    assert r.json()["body"] == "Air scatters blue light."
    assert len(fake.calls) == 1


def test_follow_up_sends_history(client, fake, db):
    chat = ask(client).json()["chat"]
    r = ask(client, "r-2", chat=chat, mode="more", text="").json()
    assert (r["chat"], r["title"], r["q"]) == (chat, "Blue sky", "Tell me more")
    sent = str(fake.calls[1])
    assert "why is sky blu" in sent and "Air scatters blue light." in sent
    saved = query(db, "SELECT chat_id, pos, role, content, question FROM messages ORDER BY pos")
    assert [m[1:3] for m in saved] == [(1, "user"), (2, "assistant"), (3, "user"), (4, "assistant")]
    assert saved[:2] == [
        (chat, 1, "user", "why is sky blu", "Why is the sky blue?"),
        (chat, 2, "assistant", "Air scatters blue light.", None),
    ]
    assert ask(client).json()["q"] == "Why is the sky blue?"  # resending the first request still finds it


def test_earlier_turns(client, fake):
    chat = ask(client).json()["chat"]
    fake.reply = {"q": "And at sunset?", "title": "x", "body": "It turns red.", "suggestions": []}
    second = ask(client, "r-2", chat=chat, text="sunset").json()
    assert (second["turn"], second["turns"]) == (2, 2)
    assert client.get(f"/v1/chats/{chat}").json() == second
    first = client.get(f"/v1/chats/{chat}?turn=1").json()
    assert (first["body"], first["turn"], first["turns"]) == ("Air scatters blue light.", 1, 2)
    assert client.get(f"/v1/chats/{chat}?turn=0").status_code == 400
    assert client.get(f"/v1/chats/{chat}?turn=3").status_code == 400
    # Asking for more about the first answer leaves out the later one.
    ask(client, "r-3", chat=chat, mode="more", text="", turn=1)
    assert "Air scatters" in str(fake.calls[2]) and "turns red" not in str(fake.calls[2])


@pytest.mark.parametrize("body", [
    {}, {"id": "a"}, {"id": "a", "text": "  "}, {"id": "a", "mode": "more"},
    {"id": "a", "text": "x", "chat": "../../x"}, {"id": "a", "text": "x", "mode": "translate"},
    {"id": "a", "text": "x", "length": "huge"},
    {"id": "a", "text": "x", "time": "x" * 61},
    {"id": "a", "text": "x" * 501},
])
def test_bad_requests_never_reach_the_model(client, fake, body):
    r = client.post("/v1/ask", json=body)
    assert (r.status_code, r.json()["error"]) == (400, "bad_request")
    assert not fake.calls


def test_model_failure_is_reported_and_can_be_retried(client, fake):
    fake.error = RuntimeError("boom")
    r = ask(client)
    assert (r.status_code, r.json()["error"]) == (502, "upstream")
    assert client.get("/v1/chats").json() == {"chats": []}
    fake.error = None
    assert ask(client).status_code == 200


def test_timeout(fake, db):
    fake.delay = 5
    with start(fake, db, model_timeout=0.1) as c:
        r = ask(c)
    assert (r.status_code, r.json()["error"]) == (504, "upstream")


def test_long_answer_is_paged_and_small(client, fake):
    fake.reply["body"] = "This is a sentence of some words. " * 25
    first = ask(client)
    assert len(first.content) < 2048
    got = first.json()
    assert got["pages"] == 4
    pages = [client.get(f"/v1/chats/{got['chat']}?page={n}").json()["body"] for n in (1, 2, 3, 4)]
    assert "".join(pages) == fake.reply["body"].strip()
    assert client.get(f"/v1/chats/{got['chat']}?page=5").status_code == 400


def test_job_that_died_is_reported_and_can_be_retried(client, db):
    query(db, "INSERT INTO jobs (id, state, started) VALUES ('r-1', 'running', ?)", time.time())
    assert client.get("/v1/jobs/r-1").status_code == 202
    assert ask(client).status_code == 202  # still running, so not started again
    query(db, "UPDATE jobs SET started = started - ?", STALE + 1)
    r = client.get("/v1/jobs/r-1")
    assert (r.status_code, r.json()["error"]) == (504, "upstream")
    assert ask(client).status_code == 200
    assert client.get("/v1/jobs/nope").status_code == 404


def test_only_recent_history_is_sent(client, fake):
    chat = ask(client, text="question 0").json()["chat"]
    for n in range(1, 8):
        ask(client, f"r-{n + 1}", chat=chat, text=f"question {n}")
    sent = str(fake.calls[-1])
    assert "question 1'" in sent and "question 0'" not in sent


def test_newest_ten_chats_come_first(client, fake):
    for n in range(12):
        fake.reply["title"] = f"Chat {n}"
        ask(client, f"r-{n}")
    titles = [c["title"] for c in client.get("/v1/chats").json()["chats"]]
    assert titles == [f"Chat {n}" for n in range(11, 1, -1)]


def test_length_reaches_the_model(client, fake):
    ask(client)
    ask(client, "r-2", length="long")
    assert ["about 40 words" in str(fake.calls[0]), "100 to 140 words" in str(fake.calls[1])] == [True, True]


def test_time_reaches_the_model(client, fake):
    ask(client, time="Sat 2 Jan 2027, 14:05, UTC+05:30")
    ask(client, "r-2")
    assert ["It is now Sat 2 Jan 2027, 14:05, UTC+05:30" in str(c) for c in fake.calls] == [True, False]


def test_delete_chat(client, fake, db):
    gone, kept = ask(client).json()["chat"], ask(client, "r-2").json()["chat"]
    for _ in range(2):  # a resend is fine
        r = client.delete(f"/v1/chats/{gone}")
        assert (r.status_code, r.json()) == (200, {"deleted": gone})
    assert [c["id"] for c in client.get("/v1/chats").json()["chats"]] == [kept]
    assert client.get(f"/v1/chats/{gone}").status_code == 404
    assert client.get(f"/v1/chats/{kept}").json()["suggestions"]
    for table in ("messages", "suggestions"):
        assert query(db, f"SELECT DISTINCT chat_id FROM {table}") == [(kept,)]
    assert client.delete(f"/v1/chats/{kept}", headers={"Authorization": "no"}).status_code == 401


def test_chat_from_before_suggestions(client, db):
    chat = ask(client).json()["chat"]
    query(db, "DELETE FROM suggestions")
    assert client.get(f"/v1/chats/{chat}").json()["suggestions"] == []


def test_short_lines():
    assert short_lines(["a?", "\U0001f600", "x" * 41, "a?", "b\nc", "d", "e"]) == ["a?", "b c", "d"]


def test_failed_batch_changes_nothing(db):
    add = ("INSERT INTO chats (id, title, updated) VALUES (?, ?, ?)", ("a", "A", 1.5))
    with pytest.raises((sqlite3.Error, TursoError)):
        asyncio.run(db.batch([add, add]))
    assert query(db, "SELECT * FROM chats") == []
    asyncio.run(db.batch([add]))
    assert query(db, "SELECT * FROM chats") == [("a", "A", 1.5)]


@pytest.mark.parametrize("raw, want", [
    ("**Bold** and *soft* `code`", "Bold and soft code"),
    ("2*3*4 and snake_case_name", "2*3*4 and snake_case_name"),
    ("## Title\n\n* one\n* two", "Title\n- one\n- two"),
    ("[link](https://x.y)", "link"),
    ("CO\u2082 is 20\u00b0C \u2014 it\u2019s fine \U0001f600", "CO2 is 20\u00b0C - it's fine"),
    ("caf\u00e9 \u20ac5", "caf\u00e9 \u20ac5"),
    ("\u0101p k\u0101 n\u0101m, \u0141\u00f3d\u017a", "ap ka nam, L\u00f3dz"),
    ("\u0928\u092e\u0938\u094d\u0924\u0947", ""),
])
def test_clean(raw, want):
    assert clean(raw) == want


@pytest.mark.parametrize("raw, want", [
    ("Plain *soft* and **bold** `a_b*c*`", "Plain soft and **bold** `a_b*c*`"),
    ("## **Title** ##\n\n* one\n  + two\n3) three", "# Title\n- one\n- two\n3. three"),
    ("Run:\n```bash\nif x:\n    y \u2014 \u2018z\u2019\n\n```\nDone", "Run:\n```\nif x:\n  y - 'z'\n```\nDone"),
    ("```\nnever closed", "```\nnever closed\n```"),
    ("```\n```\nhi", "hi"),
    ("an **unclosed bold and ` tick", "an unclosed bold and tick"),
    ("| a | b |\n|---|---|\n| 1 | 2 |\n\n---\n[l](http://x)", "a, b\n1, 2\nl"),
    ("2*3*4 snake_case __b__ -5", "2*3*4 snake_case **b** -5"),
    ("\U0001f600", ""),
])
def test_clean_markdown(raw, want):
    assert clean_markdown(raw) == want
    assert clean_markdown(want) == want


def test_paginate_without_spaces():
    assert paginate("x" * 25, 10) == ["x" * 10, "x" * 10, "x" * 5]
