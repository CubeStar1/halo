import asyncio
import json
from contextlib import contextmanager
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from pydantic_ai.messages import ModelResponse, ToolCallPart
from pydantic_ai.models.function import FunctionModel

from halo.config import Settings
from halo.llm import make_agent
from halo.main import app
from halo.text import clean, clean_markdown, paginate

AUTH = {"Authorization": "Bearer secret"}


class Fake:
    """A model that returns set replies and records what it was sent."""

    def __init__(self):
        self.calls, self.delay, self.error = [], 0.0, None
        self.reply = {"q": "Why is the sky blue?", "title": "Blue sky", "body": "Air scatters blue light."}

    async def __call__(self, messages, info):
        self.calls.append(messages)
        await asyncio.sleep(self.delay)
        if self.error:
            raise self.error
        return ModelResponse(parts=[ToolCallPart(info.output_tools[0].name, self.reply)])


@pytest.fixture
def fake():
    return Fake()


@pytest.fixture
def client(fake, tmp_path):
    with start(fake, tmp_path) as c:
        yield c


@contextmanager
def start(fake, path, **kw):
    kw = {"reply_wait": 0.5, "model_timeout": 2, **kw}
    settings = Settings(watch_token="secret", model="test", data_dir=path, **kw)
    with patch("halo.main.get_settings", return_value=settings), TestClient(app, headers=AUTH) as c:
        app.state.halo.agent = make_agent(FunctionModel(fake))
        yield c


def ask(client, id="r-1", **kw):
    return client.post("/v1/ask", json={"id": id, "text": "why is sky blu", **kw})


def test_ask_saves_a_chat_that_survives_a_restart(client, fake, tmp_path):
    r = ask(client)
    assert r.status_code == 200
    got = r.json()
    assert got == {"chat": got["chat"], "title": "Blue sky", "q": "Why is the sky blue?",
                   "body": "Air scatters blue light.", "page": 1, "pages": 1, "turn": 1, "turns": 1}
    with start(fake, tmp_path) as again:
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


def test_follow_up_sends_history(client, fake, tmp_path):
    chat = ask(client).json()["chat"]
    r = ask(client, "r-2", chat=chat, mode="more", text="").json()
    assert (r["chat"], r["title"], r["q"]) == (chat, "Blue sky", "Tell me more")
    sent = str(fake.calls[1])
    assert "why is sky blu" in sent and "Air scatters blue light." in sent
    saved = json.loads((tmp_path / "chats" / f"{chat}.json").read_text(encoding="utf-8"))
    assert [m["role"] for m in saved["messages"]] == ["user", "assistant"] * 2
    assert saved["messages"][:2] == [
        {"role": "user", "content": "why is sky blu", "id": "r-1", "question": "Why is the sky blue?"},
        {"role": "assistant", "content": "Air scatters blue light."},
    ]
    assert ask(client).json()["q"] == "Why is the sky blue?"  # resending the first request still finds it


def test_earlier_turns(client, fake):
    chat = ask(client).json()["chat"]
    fake.reply = {"q": "And at sunset?", "title": "x", "body": "It turns red."}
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


def test_timeout(fake, tmp_path):
    fake.delay = 5
    with start(fake, tmp_path, model_timeout=0.1) as c:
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


def test_unreadable_chat_file_is_skipped(fake, tmp_path):
    (tmp_path / "chats").mkdir()
    (tmp_path / "chats" / "bad.json").write_text("{")
    with start(fake, tmp_path) as c:
        assert c.get("/v1/chats").json() == {"chats": []}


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
