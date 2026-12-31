"""Where Cloudflare starts the Worker."""

import patches  # noqa: F401  (must be first)

# Loaded here because Cloudflare saves the state after startup. Loading it
# during the first request instead would take several seconds.
import pydantic_ai.models.openai  # noqa: F401
from workers import asgi

from halo.main import app

Default = asgi.entrypoint(app)
