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

- Answer directly. No preamble or follow-up offers.
- Simple answers are plain sentences. Use markdown only where it helps: `code` and fenced code blocks \
for code and commands, **bold** for the few words that matter most, numbered lists for steps, and short \
bullets or headings for comparisons and options. No tables, links, italics or emoji.
- The screen fits about 22 characters of code or text on a line, so keep code short.
- Use only Latin letters. Write other scripts, such as Hindi or Kannada, in romanised form.
- Questions are typed on a tiny keyboard, so expect terse, misspelled input and infer the meaning. \
Letters are often one key off on a QWERTY layout. \
If it is truly ambiguous, answer the likeliest reading.
- You have no live data beyond the date and time given here. If the answer depends on it, say so briefly."""

LENGTHS = {  # the lengths the watch can choose
    "short": "Answer in about 20 words",
    "medium": "Answer in about 40 words",
    "long": "The user wants a detailed answer. Write 100 to 140 words, adding reasons, tips or examples",
}

MODES = {
    "more": "Tell me more about your last answer. Use up to 150 words.",
    "shorter": "Give your last answer again in 15 words or fewer.",
}
LABELS = {"more": "Tell me more", "shorter": "Shorter"}


class Reply(BaseModel):
    q: str = Field(description="The user's question with spelling and grammar fixed, meaning unchanged")
    title: str = Field(description="A name for this chat, at most 40 characters")
    body: str = Field(description="The answer shown on the watch")
    suggestions: list[str] = Field(
        description="Three different questions the user is likely to ask next, in their words. "
        "Each must make sense in this chat and be at most 20 characters, such as 'How long for soft?'"
    )


def build_prompt(mode: str | None, text: str) -> str:
    return MODES[mode] if mode else text


def make_agent(model: Model | str) -> Agent[None, Reply]:
    return Agent(
        model,
        output_type=Reply,
        instructions=INSTRUCTIONS,
        model_settings=ModelSettings(max_tokens=4000, thinking="low"),
    )


async def ask(agent: Agent[None, Reply], prompt: str, past: list[Message], length: str, time: str = "") -> Reply:
    history: list[ModelMessage] = []
    for m in past:
        if m.role == "user":
            history.append(ModelRequest(parts=[UserPromptPart(content=m.content)]))
        else:
            history.append(ModelResponse(parts=[TextPart(content=m.content)]))
    extra = f"{LENGTHS[length]}, unless the question asks for another length."
    if time:
        extra += f" It is now {time} where the user is."
    return (await agent.run(prompt, message_history=history, instructions=extra)).output
