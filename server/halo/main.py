"""HTTP API for the watch. See docs/api.md."""

import asyncio
import hmac
import logging
import secrets
import time
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from dataclasses import dataclass, field
from typing import Annotated, Literal

from fastapi import Depends, FastAPI, Header, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field, StringConstraints
from pydantic_ai import Agent
from starlette.exceptions import HTTPException

from . import llm
from .config import Settings, get_settings
from .store import Chat, Message, Store
from .text import clean_markdown, one_line, paginate

log = logging.getLogger("halo")
JOB_TTL = 600


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str):
        self.status, self.code, self.message = status, code, message


class AskBody(BaseModel):
    id: Annotated[str, StringConstraints(min_length=1, max_length=64)]
    chat: str | None = None
    mode: Literal["explain", "define", "more", "shorter"] | None = None
    text: Annotated[str, StringConstraints(strip_whitespace=True, max_length=500)] = ""
    turn: Annotated[int, Field(ge=1)] | None = None  # for more and shorter: the answer they are about


@dataclass
class Job:
    request_id: str
    task: asyncio.Task[dict]
    id: str = field(default_factory=lambda: "j-" + secrets.token_hex(6))
    created: float = field(default_factory=time.monotonic)


def answer(chat: Chat, turn: int, page: int = 1) -> dict:
    """One question and its reply, as the watch expects them. Turns count from 1."""
    turns = len(chat.messages) // 2
    if not 1 <= turn <= turns:
        raise ApiError(400, "bad_request", "No such turn")
    question, reply = chat.messages[2 * turn - 2].question, chat.messages[2 * turn - 1].content
    pages = paginate(reply)
    if not 1 <= page <= len(pages):
        raise ApiError(400, "bad_request", "No such page")
    return {
        "chat": chat.id,
        "title": chat.title,
        "q": question,
        "body": pages[page - 1],
        "page": page,
        "pages": len(pages),
        "turn": turn,
        "turns": turns,
    }


@dataclass
class State:
    settings: Settings
    store: Store
    agent: Agent[None, llm.Reply]
    jobs: dict[str, Job] = field(default_factory=dict)


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    settings = get_settings()
    app.state.halo = State(settings, Store(settings.data_dir), llm.make_agent(settings.model))
    yield


def get_state(request: Request) -> State:
    return request.app.state.halo


StateDep = Annotated[State, Depends(get_state)]


def check_token(state: StateDep, authorization: Annotated[str, Header()] = "") -> None:
    expected = f"Bearer {state.settings.watch_token.get_secret_value()}"
    if not hmac.compare_digest(authorization.encode(), expected.encode()):
        raise ApiError(401, "auth", "Watch token not accepted")


app = FastAPI(
    title="Halo",
    lifespan=lifespan,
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


async def run(state: State, body: AskBody, chat: Chat | None) -> dict:
    prompt = llm.build_prompt(body.mode, body.text)
    past = chat.messages if chat else []
    if body.mode in llm.LABELS and body.turn:
        past = past[: 2 * body.turn]  # so "your last answer" is the one being read
    try:
        async with asyncio.timeout(state.settings.model_timeout):
            reply = await llm.ask(state.agent, prompt, past)
    except TimeoutError:
        raise ApiError(504, "upstream", "That took too long. Try again.")
    except Exception:
        log.exception("Model call failed")
        raise ApiError(502, "upstream", "Couldn't get an answer")
    text = clean_markdown(reply.body)
    if not text:
        raise ApiError(502, "upstream", "Can't show that answer here")
    q = llm.LABELS.get(body.mode or "") or one_line(reply.q, 120) or one_line(body.text, 120)
    user = Message(role="user", content=prompt, id=body.id, question=q)
    assistant = Message(role="assistant", content=text)
    saved = state.store.add(chat.id if chat else None, one_line(reply.title, 40) or one_line(q, 40), user, assistant)
    return answer(saved, len(saved.messages) // 2)


async def result(job: Job, seconds: float) -> JSONResponse:
    # asyncio.wait leaves the task running if time runs out or the watch disconnects.
    await asyncio.wait([job.task], timeout=seconds)
    if not job.task.done():
        return JSONResponse({"job": job.id}, 202)
    return JSONResponse(job.task.result())


@app.post("/v1/ask")
async def ask(body: AskBody, state: StateDep) -> JSONResponse:
    now = time.monotonic()
    wait = state.settings.reply_wait
    for old in [j for j in state.jobs.values() if j.task.done() and now - j.created > JOB_TTL]:
        del state.jobs[old.id]

    # A resend joins the first attempt, unless that failed.
    for job in state.jobs.values():
        if job.request_id == body.id and not (job.task.done() and job.task.exception()):
            return await result(job, wait)
    if found := state.store.find_request(body.id):
        return JSONResponse(answer(*found))

    chat = state.store.chats.get(body.chat) if body.chat else None
    if body.chat and not chat:
        raise ApiError(400, "bad_request", "Chat not found")
    if body.mode in llm.LABELS:
        if not chat:
            raise ApiError(400, "bad_request", "Nothing to follow up on")
    elif not body.text:
        raise ApiError(400, "bad_request", "Type a question first")

    job = Job(body.id, asyncio.create_task(run(state, body, chat)))
    state.jobs[job.id] = job
    return await result(job, wait)


@app.get("/v1/jobs/{job_id}")
async def get_job(job_id: str, state: StateDep) -> JSONResponse:
    if job_id not in state.jobs:
        raise ApiError(404, "bad_request", "That answer has expired")
    return await result(state.jobs[job_id], 0)


@app.get("/v1/chats")
async def list_chats(state: StateDep) -> dict:
    return {"chats": [{"id": c.id, "title": c.title} for c in state.store.recent(10)]}


@app.get("/v1/chats/{chat_id}")
async def get_chat(chat_id: str, state: StateDep, turn: int | None = None, page: int = 1) -> dict:
    if chat_id not in state.store.chats:
        raise ApiError(404, "bad_request", "Chat not found")
    chat = state.store.chats[chat_id]
    return answer(chat, len(chat.messages) // 2 if turn is None else turn, page)
