# API

Implemented in `server/halo/main.py`.

All requests: `Authorization: Bearer <watch token>`, JSON, over HTTPS (plain HTTP on localhost). The top level of every response is a JSON object. Keep responses small: aim for under 2 KB, then tune on the real watch.

## POST /v1/ask
```json
{"id": "r-81f2", "chat": "a1", "length": "medium", "text": "why is sky blu"}
```
| Field | Notes |
|---|---|
| `id` | Made by the watch. Resending the same `id` must return the same result, not ask the model twice. After a failure, resending tries again. |
| `chat` | Leave out to start a new chat. |
| `mode` | Optional: `more`, `shorter`. |
| `length` | Optional: `short`, `medium` (default) or `long`, for about 20, 40 or 120 words. |
| `time` | Optional: the watch's date, time and time zone as text, such as `Sat 2 Jan 2027, 14:05, UTC+05:30`. |
| `turn` | Optional, for `more` and `shorter`: which answer they are about. Default is the last. |
| `text` | At most 500 characters. Required, except for `more` and `shorter`, which act on the last reply. |

Finished (200):
```json
{"chat": "a1", "title": "Why is the sky blue?", "q": "Why is the sky blue?", "body": "Air scatters blue light more than red, so blue reaches you from all over the sky.", "page": 1, "pages": 1, "turn": 1, "turns": 1, "suggestions": ["Why red at sunset?", "Is space black?"]}
```
`body` can contain `# ` headings, `- ` and `1. ` lists, `**bold**`, `` `code` `` and ``` code blocks, and nothing else of markdown. Joining the pages in order, with nothing between them, gives the whole answer. `q` is the cleaned-up question shown in the bubble. `title` names the chat in lists. `turn` counts questions in the chat from 1. `suggestions` has up to three questions the user may ask next, at most 40 characters each; it can be empty.

Still working after a few seconds (202): `{"job": "r-81f2"}`. The job is the `id` of the request.

## GET /v1/jobs/:id
Same responses as above. Poll about every 2 seconds, and give up after about 30.

## GET /v1/chats
```json
{"chats": [{"id": "a1", "title": "Why is the sky blue?"}]}
```
Newest first, at most 10.

## GET /v1/chats/:id?turn=1&page=1
One question and answer from that chat, by default the last, in the same shape as a finished answer. Also used to fetch later pages.

## DELETE /v1/chats/:id
Deletes the chat and everything in it: `{"deleted": "a1"}`. Deleting it again gives the same reply.

## Errors
`{"error": "upstream", "message": "Couldn't get an answer"}` with codes `auth`, `bad_request`, `upstream`. HTTP status: `auth` 401, `bad_request` 400 or 404, `upstream` 502 or 504. Messages must fit on two watch lines (about 40 characters).

## Prompt requirements
- Answer directly in about the chosen number of words, with simple markdown only where it helps. No tables, emoji or preamble.
- Expect terse, misspelled input from a tiny keyboard and infer the meaning. If it is truly ambiguous, answer the likeliest reading.
- `more`: up to about 150 words, split into pages by the server.
- Send only recent turns as history, to keep cost and delay down.
