"""Settings, from wrangler.jsonc, server/.env (local) and Cloudflare secrets (deployed)."""

import os
from typing import Any

from pydantic import BaseModel, Field, SecretStr

# Each provider's library looks for its own key in the environment.
PROVIDER_KEYS = ("OPENAI_API_KEY", "ANTHROPIC_API_KEY", "GOOGLE_API_KEY")


class Settings(BaseModel):
    watch_token: SecretStr = Field(min_length=1)
    model: str  # provider:model
    reply_wait: float = 4  # seconds to hold a request before returning a job
    model_timeout: float = 26  # Cloudflare stops the work 30 seconds after the reply


def get_settings(env: Any) -> Settings:
    """`env` is the Worker's environment."""
    os.environ["PYDANTIC_AI_NO_BANNER"] = os.environ["PYDANTIC_AI_NO_VERSION_CHECK"] = "1"
    for name in PROVIDER_KEYS:
        if value := getattr(env, name, None):
            os.environ[name] = value
    return Settings(watch_token=getattr(env, "WATCH_TOKEN", ""), model=env.MODEL)
