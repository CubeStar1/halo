"""The only file that knows about the model. Works with any Pydantic AI provider."""

from pydantic import BaseModel, Field
from pydantic_ai import Agent
from pydantic_ai.messages import ModelMessage, ModelRequest, ModelResponse, TextPart, UserPromptPart
from pydantic_ai.models import Model
from pydantic_ai.settings import ModelSettings

from .store import Message

HISTORY = 12  # messages, so 6 questions and answers

INSTRUCTIONS = """\
You answer questions on a small round smartwatch screen.

- Answer directly in about 40 words unless asked for more detail. No preamble or follow-up offers.
- Simple answers are plain sentences. Use markdown only where it helps: `code` and fenced code blocks \
for code and commands, **bold** for the few words that matter most, numbered lists for steps, and short \
bullets or headings for comparisons and options. No tables, links, italics or emoji.
- The screen fits about 22 characters of code or text on a line, so keep code short.
- Use only Latin letters. Write other scripts, such as Hindi or Kannada, in romanised form.
- Questions are typed on a tiny keyboard, so expect terse, misspelled input and infer the meaning. \
Letters are often one key off on a QWERTY layout. \
If it is truly ambiguous, answer the likeliest reading.
- You have no live data. If the answer depends on it, say so briefly."""

MODES = {
    "explain": "Explain this simply, for someone new to it: {text}",
    "define": "Define this word or phrase, with a short example: {text}",
    "more": "Tell me more about your last answer. Use up to 150 words.",
    "shorter": "Give your last answer again in 15 words or fewer.",
}
LABELS = {"more": "Tell me more", "shorter": "Shorter"}


class Reply(BaseModel):
    q: str = Field(description="The user's question with spelling and grammar fixed, meaning unchanged")
    title: str = Field(description="A name for this chat, at most 40 characters")
    body: str = Field(description="The answer shown on the watch")


def build_prompt(mode: str | None, text: str) -> str:
    return MODES[mode].format(text=text) if mode else text


def make_agent(model: Model | str) -> Agent[None, Reply]:
    return Agent(
        model,
        output_type=Reply,
        instructions=INSTRUCTIONS,
        model_settings=ModelSettings(max_tokens=4000, thinking="low"),
    )


async def ask(agent: Agent[None, Reply], prompt: str, past: list[Message]) -> Reply:
    history: list[ModelMessage] = []
    for m in past[-HISTORY:]:
        if m.role == "user":
            history.append(ModelRequest(parts=[UserPromptPart(content=m.content)]))
        else:
            history.append(ModelResponse(parts=[TextPart(content=m.content)]))
    return (await agent.run(prompt, message_history=history)).output
