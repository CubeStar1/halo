# Watch chat: a general AI chat client for the Garmin Forerunner 265

Handoff from a design conversation on 2026-12-31. The design is approved. No app or server code exists yet.

## Goal
A general chat app on the owner's Forerunner 265 that talks to Claude through a small server. It should feel as clean as the Claude app. It is for personal use, sideloaded over USB.

## Decided by the owner
- General chat. NOT scoped to workouts or health. Do not request health permissions or send watch stats.
- Use a server between the watch and Claude, because of the watch's hardware limits.
- Visual design as in `design/` (approved).
- Text input by on-screen keyboard. The 265 has no microphone.

## Proposed, not yet confirmed by the owner
- Hosting on Cloudflare Workers with D1 for chat history.
  The conversation first suggested Workers KV. Prefer D1: KV is eventually consistent, so a poll or follow-up right after a write can read stale data.
- Model `claude-haiku-5-5` for speed. Check it is current at https://docs.claude.com before use.
- The API in `docs/api.md`.
- The build order below.

## Ask the owner before starting
1. Windows, macOS or Linux? (Affects SDK setup and how files get onto the watch.)
2. Cloudflare Workers fine, and do they have an account?
3. 265 or 265S? The design is 416x416 (265). The 265S has a smaller, 360x360 screen.
4. Which language should "Translate" target by default?
5. What should the app be called? "Watch chat" is a placeholder.

## Architecture
Watch app (Monkey C) -> Bluetooth -> Garmin Connect on the phone -> HTTPS -> Worker -> Claude API

- Watch: draws screens, handles input, sends short requests, stores only the current chat ID and last answer.
- Server: holds the Claude API key and system prompt, stores history, fixes up terse or misspelled input, splits replies into pages.

## Build order
1. Server, tested with curl.
2. Bare watch app: send one fixed question, show the reply as plain text. **Get this working on the real watch before any design work.**
3. Home, Thinking and Answer, with custom fonts.
4. Keyboard (hardest part).
5. Quick asks, Chats, Follow up, Phone not connected, Glance.

## Division of work
Claude Code writes the code and can run command-line builds if the SDK is installed. The owner runs the simulator, copies the `.prg` to `GARMIN/APPS` and tests on the watch. Ask for a photo or description of the result; do not claim a watch build works until the owner confirms it.

## Suggested layout
```
server/   Worker, database schema, tests
watch/    manifest.xml, monkey.jungle, source/, resources/
```

## Constraints and traps
Items marked (verify) come from general knowledge and were not checked against current docs. Check them in the installed SDK's docs and its Forerunner 265 device files.

- Product ID should be `fr265` (`fr265s` for the small one). (verify)
- Memory limits differ by app type, and glances get far less than the main app. Read the real limits from the device files. (verify)
- `Communications.makeWebRequest` needs the `Communications` permission and HTTPS, and goes through the phone. Useful errors: `-104` no phone connection, `-300` timeout, `-402` response too large, `-403` out of memory parsing the response. (verify)
- Requests can time out before Claude answers, so the API can return a job to poll.
- Replies do not stream to the watch.
- No HTML or CSS. Text and shapes are drawn at pixel positions. Wrap text yourself, or use the SDK's text-fitting helpers.
- Custom fonts are bitmap fonts, one per size, holding only the glyphs you include. The supplied fonts cover Latin only. "Translate" and Indian-language replies (Devanagari, Kannada) will show missing glyphs unless the server returns a romanised form or the watch falls back to a system font that has them. Decide this early.
- Have the server strip markdown, emoji and unsupported characters.
- `WatchUi.TextPicker` is the built-in keyboard and cannot be restyled. Use it as a stopgap until the custom one works.
- Every action must also work with the physical buttons, since touch can be turned off: START selects, UP/DOWN scroll, BACK goes back.
- AMOLED: keep backgrounds pure black and avoid keeping the screen lit.

## Security
- The Claude API key lives only in the server's secrets. Never put it in the watch app or in git.
- The watch sends a separate bearer token, entered through Connect IQ app settings or a git-ignored file. A token inside a build can be extracted, so it must be easy to replace.
- Enforce a daily request limit on the server and set a spending limit in the Claude Console.
- Never commit the Garmin developer key. Tell the owner to back it up.

## Design rules
- Read `docs/design.md` for exact positions, colours and type.
- Use the ring symbol in the design. Do not use Claude's or Anthropic's logo, and do not present this as an official app.

## Links
- Garmin docs: https://developer.garmin.com/connect-iq/connect-iq-basics/getting-started/
- Claude API docs: https://docs.claude.com
- Editable mockup (private to the owner): https://claude.ai/artifact/CRpk8APeNFF9FdVEhoMKqe
  A complete copy is in `design/`, so the link is not needed.
