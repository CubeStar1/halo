# Halo server

FastAPI server between the watch and the model. Chats are JSON files in `data/chats/`.

```
cp .env.example .env      # then add your API key and a watch token
uv run run.py
uv run pytest
```

Settings are defined in `halo/config.py`. To change provider, edit `MODEL` in `.env` (`provider:model`) and set that provider's key.
OpenAI, Anthropic and Google are installed. For others, add the matching `pydantic-ai-slim` extra with `uv add`.

Run one process only: chats and pending answers are held in memory. The API is in `../docs/api.md`.
