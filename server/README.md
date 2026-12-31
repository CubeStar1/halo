# Halo server

FastAPI server between the watch and the model. It runs on Vercel, with chats in a Turso (SQLite) database. On a PC it uses a SQLite file instead, so no accounts are needed. Needs `uv`.

```
cp .env.example .env      # then add your API key and a watch token
uv run run.py             # http://localhost:8000, chats in data/halo.db
uv run pytest
```

| File | What it does |
|---|---|
| `app.py` | Where Vercel finds the app |
| `halo/` | The app: routes, model calls, storage and text clean-up |
| `halo/db.py` | The two databases: Turso and the SQLite file |
| `schema.sql` | Database tables |
| `vercel.json` | Vercel settings, including the region (`bom1` is Mumbai) |
| `.vercelignore` | Keeps `.env` and local chats from being uploaded |

## Deploy

You need a Vercel account and Node.js. Run the commands in `server`.

1. `npx vercel login`, then `npx vercel link` to create the project. If Vercel asks for a framework, choose FastAPI.
2. In the Vercel dashboard, under **Storage**, create a Turso database in the same region as the server and connect it to the project. Untick "Create Database Branch For Deployment", so every deployment uses the same chats, and turn Sensitive off for step 4.
3. In the project's **Settings > Environment Variables**, add `OPENAI_API_KEY` and `WATCH_TOKEN` for Production.
4. Create the tables:
   ```
   npx vercel env pull turso.env --environment=production
   uv run --env-file turso.env setup_db.py
   ```
   Then delete `turso.env`, because it holds the database token.
5. `npx vercel deploy --prod`. It prints the server's address.

After a code change, only step 5 is needed. `npx vercel logs <address>` shows the logs.

`setup_db.py` only creates missing tables. To change an existing table, run the SQL yourself in the Turso dashboard and update `schema.sql`.

## Changing provider

Set `MODEL` (`provider:model`) and that provider's key, in `.env` on a PC and in Vercel's settings online. OpenAI, Anthropic and Google are installed. For others, add the matching `pydantic-ai-slim` extra with `uv add`.

The API is in `../docs/api.md`.
