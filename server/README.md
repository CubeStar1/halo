# Halo server

FastAPI server between the watch and the model. It runs on Cloudflare Workers, with chats in a D1 (SQLite) database. Needs `uv` and Node.js.

```
cp .env.example .env      # then add your API key and a watch token
uv run run.py             # Cloudflare's local runtime, on http://localhost:8000
uv run pytest
```

Locally, chats are kept in `.wrangler/state/`. Nothing is sent to Cloudflare.

| File | What it does |
|---|---|
| `wrangler.jsonc` | Worker settings: name, database, default model |
| `migrations/` | Database tables. `run.py` applies new ones to the local database |
| `src/entry.py` | Where Cloudflare starts the Worker |
| `src/patches.py` | Lets the OpenAI library load on Workers |
| `src/halo/` | The app: routes, model calls, storage and text clean-up |

## Changing provider

Set `MODEL` in `.env` (`provider:model`) and that provider's key. Only OpenAI is installed, because all three providers together are 72 MB and a Worker can be at most 64 MB. For another, change the `pydantic-ai-slim[openai]` extra in `pyproject.toml` to `anthropic` or `google`, and the `pydantic_ai.models.openai` import in `src/entry.py` to match. Neither has been tried on Workers yet.

The API is in `../docs/api.md`.
