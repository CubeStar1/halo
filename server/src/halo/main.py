"""HTTP API for the watch. See docs/api.md."""

import asyncio
import hmac
import logging
from collections.abc import Callable
from dataclasses import dataclass
from typing import Annotated, Any, Literal

from fastapi import Depends, FastAPI, Header, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field, StringConstraints
from pydantic_ai import Agent
from starlette.exceptions import HTTPException

from . import llm
from .config import Settings, get_settings
from .store import D1, Store, Turn
from .text import clean_markdown, one_line, paginate

log = logging.getLogger("halo")


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str):
        self.status, self.code, self.message = status, code, message


class AskBody(BaseModel):
    id: Annotated[str, StringConstraints(min_length=1, max_length=64)]
    chat: str | None = None
    mode: Literal["explain", "define", "more", "shorter"] | None = None
    text: Annotated[str, StringConstraints(strip_whitespace=True, max_length=500)] = ""
    turn: Annotated[int, Field(ge=1)] | None = None  # for more and shorter: the answer they are about


def page_of(t: Turn | None, page: int = 1) -> dict:
    """One question and its reply, as the watch expects them."""
    if not t:
        raise ApiError(400, "bad_request", "No such turn")
    pages = paginate(t.reply)
    if not 1 <= page <= len(pages):
        raise ApiError(400, "bad_request", "No such page")
    return {
        "chat": t.chat,
        "title": t.title,
        "q": t.question,
        "body": pages[page - 1],
        "page": page,
        "pages": len(pages),
        "turn": t.turn,
        "turns": t.turns,
    }


@dataclass
class State:
    settings: Settings
    store: Store
    agent: Callable[[], Agent[None, llm.Reply]]
    keep_alive: Callable[[Any], Any]  # lets a task outlast the request that started it


_settings: Settings | None = None
_agent: Agent[None, llm.Reply] | None = None


def get_agent() -> Agent[None, llm.Reply]:
    """Made for the first question, because it is slow and most requests do not need it."""
    global _agent
    if not _agent:
        _agent = llm.make_agent(_settings.model)
    return _agent


async def get_state(request: Request) -> State:
    global _settings
    from workers import wait_until  # only exists on Cloudflare

    env = request.scope["env"]
    if not _settings:
        _settings = get_settings(env)
    return State(_settings, Store(D1(env.DB)), get_agent, wait_until)


StateDep = Annotated[State, Depends(get_state)]


async def check_token(state: StateDep, authorization: Annotated[str, Header()] = "") -> None:
    expected = f"Bearer {state.settings.watch_token.get_secret_value()}"
    if not hmac.compare_digest(authorization.encode(), expected.encode()):
        raise ApiError(401, "auth", "Watch token not accepted")


app = FastAPI(
    title="Halo",
    dependencies=[Depends(check_token)],
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)


@app.exception_handler(ApiError)
async def on_api_error(_: Request, e: ApiError) -> JSONResponse:
    return JSONResponse({"error": e.code, "message": e.message}, e.status)


@app.exception_handler(RequestValidationError)
async def on_invalid(_: Request, e: RequestValidationError) -> JSONResponse:
    log.info("Bad request: %s", e.errors())
    return JSONResponse({"error": "bad_request", "message": "Request not understood"}, 400)


@app.exception_handler(HTTPException)
async def on_http_error(_: Request, e: HTTPException) -> JSONResponse:
    return JSONResponse({"error": "bad_request", "message": "Not found"}, e.status_code)


async def answer(state: State, body: AskBody, turns: int) -> None:
    """Ask the model and save the result. `turns` is the number already in the chat."""
    prompt = llm.build_prompt(body.mode, body.text)
    # For more and shorter, "your last answer" is the one being read.
    upto = min(body.turn, turns) if body.mode in llm.LABELS and body.turn else turns
    past = await state.store.history(body.chat, upto, llm.HISTORY) if body.chat else []
    try:
        async with asyncio.timeout(state.settings.model_timeout):
            reply = await llm.ask(state.agent(), prompt, past)
    except TimeoutError:
        raise ApiError(504, "upstream", "That took too long. Try again.")
    text = clean_markdown(reply.body)
    if not text:
        raise ApiError(502, "upstream", "Can't show that answer here")
    q = llm.LABELS.get(body.mode or "") or one_line(reply.q, 120) or one_line(body.text, 120)
    title = one_line(reply.title, 40) or one_line(q, 40)
    await state.store.finish(body.id, body.chat, title, prompt, q, text)


async def run(state: State, body: AskBody, turns: int) -> None:
    try:
        await answer(state, body, turns)
    except ApiError as e:
        await state.store.fail(body.id, e.status, e.code, e.message)
    except Exception:
        log.exception("Could not answer")
        await state.store.fail(body.id, 502, "upstream", "Couldn't get an answer")


async def result(state: State, job_id: str) -> JSONResponse:
    job = await state.store.job(job_id)
    if not job:
        raise ApiError(404, "bad_request", "That answer has expired")
    if job.state == "running":
        return JSONResponse({"job": job_id}, 202)
    if job.state == "failed":
        raise ApiError(job.status or 504, job.code or "upstream", job.message or "That took too long. Try again.")
    return JSONResponse(page_of(await state.store.turn(job.chat_id, job.turn)))


@app.post("/v1/ask")
async def ask(body: AskBody, state: StateDep) -> JSONResponse:
    turns = await state.store.turns(body.chat) if body.chat else 0
    if body.chat and not turns:
        raise ApiError(400, "bad_request", "Chat not found")
    if body.mode in llm.LABELS:
        if not turns:
            raise ApiError(400, "bad_request", "Nothing to follow up on")
    elif not body.text:
        raise ApiError(400, "bad_request", "Type a question first")

    # A resend does not ask again, unless the first attempt failed.
    if await state.store.claim(body.id):
        task = asyncio.create_task(run(state, body, turns))
        state.keep_alive(task)
        # asyncio.wait leaves the task running if time runs out.
        await asyncio.wait([task], timeout=state.settings.reply_wait)
    return await result(state, body.id)


@app.get("/v1/jobs/{job_id}")
async def get_job(job_id: str, state: StateDep) -> JSONResponse:
    return await result(state, job_id)


@app.get("/v1/chats")
async def list_chats(state: StateDep) -> dict:
    return {"chats": await state.store.recent(10)}


@app.get("/v1/chats/{chat_id}")
async def get_chat(chat_id: str, state: StateDep, turn: int | None = None, page: int = 1) -> dict:
    turns = await state.store.turns(chat_id)
    if not turns:
        raise ApiError(404, "bad_request", "Chat not found")
    return page_of(await state.store.turn(chat_id, turns if turn is None else turn), page)
