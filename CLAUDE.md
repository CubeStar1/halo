# Halo: a general AI chat client for the Garmin Forerunner 265

Handoff from a design conversation on 2026-12-31. The design is approved. The server exists in `server/`; the full watch app is in `watch/`, and the owner has confirmed it works on the real watch.

## Goal
A general chat app on the owner's Forerunner 265 that talks to an AI model through a small server. It should feel as clean as the Claude app. It is for personal use, sideloaded over USB.

## Decided by the owner
- General chat. NOT scoped to workouts or health. Do not request health permissions or send watch stats.
- Use a server between the watch and the model, because of the watch's hardware limits.
- Visual design as in `design/` (approved).
- Text input by on-screen keyboard. The 265 has no microphone.

- The app is called Halo. The watch is a Forerunner 265 (416x416). Development is on Windows.
- Server: Python, FastAPI and Pydantic AI, so the model provider can be swapped. Start with OpenAI `gpt-6-luna`.
- The server runs on Vercel (Python, Mumbai) with a Turso database, since 2027-01-01. It ran on Cloudflare Workers with D1 for a day, but Python went over the free plan's 10 ms of CPU per request. On a PC it uses a SQLite file. Messages keep `user` and `assistant` roles.
- The address is in `watch/server_url.txt` (git-ignored). Deploy with `npx vercel deploy --prod` in `server/`; pushing to GitHub does not deploy.
- No Translate for now.
- No Quick asks. Home has Chats and Length. Answer length is chosen on the watch (short, medium, long), the model suggests follow-up questions, and holding a chat deletes it. (Added 2027-01-01; the owner has confirmed it all works on the real watch.)
- Always use `uv` for Python setup and running.

## Architecture
Watch app (Monkey C) -> Bluetooth -> Garmin Connect on the phone -> HTTPS -> FastAPI server (Vercel) -> model provider

- Watch: draws screens, handles input, sends short requests, stores only the current chat ID and last answer.
- Server: holds the provider API key and system prompt, stores history, fixes up terse or misspelled input, splits replies into pages.

## Build order
1. Server, tested with curl. (Done: answers real questions through OpenAI.)
2. Bare watch app: send one fixed question, show the reply as plain text. (Done in the simulator. The owner chose to test on the real watch later.)
3. Home, Thinking and Answer, with custom fonts. (Done in the simulator.)
4. Keyboard. (Done in the simulator.)
5. Quick asks (since removed by the owner), Chats, Follow up, Phone not connected, Glance. (Done in the simulator.)
6. Run it on the real watch. (Done on 2026-12-31, through ngrok. Battery use and holding a key for digits have not been checked specifically.)

## Division of work
Claude Code writes the code and can run command-line builds if the SDK is installed. The owner runs the simulator, copies the `.prg` to `GARMIN/APPS` and tests on the watch. Ask for a photo or description of the result; do not claim a watch build works until the owner confirms it.

## Suggested layout
```
server/   FastAPI app, schema.sql, tests, .env (git-ignored), data/ (git-ignored)
watch/    manifest.xml, monkey.jungle, source/, resources/
```

## Constraints and traps
Steps for the real watch are in `docs/run-on-watch.md`. Run `uv run run.py` in `watch/` for the simulator. It uses the address in `watch/server_url.txt`; add `--local` for the server on this PC (`http://localhost:8000`).
`uv run run.py --watch` builds `watch/bin/halo-watch.prg` with the address in `watch/server_url.txt`, or the current ngrok tunnel if that file is missing. A new address means rebuilding and copying again.

Items marked (verify) come from general knowledge and were not checked against current docs. Check them in the installed SDK's docs and its Forerunner 265 device files.

- Product ID is `fr265`. Checked: SDK 9.3.1 builds for it.
- Memory limits on the `fr265`, from its device file: watch app 768 KB, glance 64 KB.
- `Communications.makeWebRequest` needs the `Communications` permission and HTTPS, and goes through the phone. Useful errors: `-104` no phone connection, `-300` timeout, `-402` response too large, `-403` out of memory parsing the response, `-1001` HTTPS required. (Codes checked against the SDK docs.)
- Requests can time out before the model answers, so the API can return a job to poll.
- Replies do not stream to the watch.
- No HTML or CSS. Text and shapes are drawn at pixel positions. Wrap text yourself, or use the SDK's text-fitting helpers.
- Custom fonts are bitmap fonts, one per size, holding only the glyphs you include. The supplied fonts cover basic Latin only (up to U+00FF). `watch/tools/make_fonts.py` makes the bitmap fonts. The server asks for romanised replies and drops characters outside Latin.
- The server reduces answers to simple markdown and drops emoji and unsupported characters (`server/halo/text.py`). `watch/source/Markdown.mc` draws it. Change the two together.
- The screen has 16-bit colour, so dark greys can pick up a tint. See `SURFACE` in `watch/source/Ui.mc`.
- Touch comes first (owner's decision): only watches with touchscreens will be supported. Keep the buttons working simply: START selects, UP/DOWN scroll, BACK goes back.
- AMOLED: keep backgrounds pure black and avoid keeping the screen lit.

- Vercel freezes the server once it has replied, unless the remaining work is passed to `wait_until` (tested: 28 seconds of work finished with it, and stopped without it).
- The first request after a break takes about 4 seconds, later ones about 0.15 to 0.4.
- A pending answer must be read from the database, not memory: the next request may reach another copy of the server.

## Security
- Provider API keys live only in `server/.env` and, once deployed, in Vercel's environment variables. Never put it in the watch app or in git.
- The watch sends a separate bearer token, entered through Connect IQ app settings or a git-ignored file. A token inside a build can be extracted, so it must be easy to replace.
- No daily request limit on the server (owner's decision). Set a spending limit in the provider's console instead.
- Never commit the Garmin developer key. Tell the owner to back it up.

## Design rules
- Read `docs/design.md` for exact positions, colours and type.
- Use the logo made by `watch/tools/make_art.py` (two glowing arcs), not the ring in the original mockups. Do not use Claude's or Anthropic's logo, and do not present this as an official app.

## Links
- Garmin docs: https://developer.garmin.com/connect-iq/connect-iq-basics/getting-started/
- Claude API docs: https://docs.claude.com
- Editable mockup (private to the owner): https://claude.ai/artifact/CRpk8APeNFF9FdVEhoMKqe
  A complete copy is in `design/`, so the link is not needed.
