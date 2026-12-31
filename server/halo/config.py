"""Settings, read from server/.env or real environment variables."""

from pathlib import Path

from dotenv import load_dotenv
from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings

SERVER_DIR = Path(__file__).parent.parent


class Settings(BaseSettings):
    watch_token: SecretStr = Field(min_length=1)
    model: str = "openai:gpt-6-luna"  # provider:model
    # Set by the Turso integration on Vercel. Without them, chats go in a local SQLite file.
    turso_database_url: str = ""
    turso_auth_token: SecretStr = SecretStr("")
    reply_wait: float = 4  # seconds to hold a request before returning a job
    model_timeout: float = 28


def get_settings() -> Settings:
    # Loaded into the environment, not just Settings, because each provider's
    # library looks for its own key there (OPENAI_API_KEY, ANTHROPIC_API_KEY...).
    load_dotenv(SERVER_DIR / ".env")
    return Settings()
