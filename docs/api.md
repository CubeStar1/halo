# API proposal

All requests: `Authorization: Bearer <watch token>`, JSON, over HTTPS. The top level of every response is a JSON object. Keep responses small: aim for under 2 KB, then tune on the real watch.

## POST /v1/ask
```json
{"id": "r-81f2", "chat": "a1", "mode": "explain", "text": "why is sky blu"}
```
| Field | Notes |
|---|---|
| `id` | Made by the watch. Resending the same `id` must return the same result, not ask Claude twice. |
| `chat` | Leave out to start a new chat. |
| `mode` | Optional: `explain`, `translate`, `define`, `more`, `shorter`. |
| `text` | Required, except for `more` and `shorter`, which act on the last reply. |

Finished (200):
```json
{"chat": "a1", "title": "Why is the sky blue?", "q": "Why is the sky blue?", "body": "Air scatters blue light more than red, so blue reaches you from all over the sky.", "page": 1, "pages": 1}
```
`q` is the cleaned-up question shown in the bubble. `title` names the chat in lists.

Still working after a few seconds (202): `{"job": "j-19"}`

## GET /v1/jobs/:id
Same responses as above. Poll about every 2 seconds, and give up after about 30.

## GET /v1/chats
```json
{"chats": [{"id": "a1", "title": "Why is the sky blue?"}]}
```
Newest first, at most 10.

## GET /v1/chats/:id?page=1
The last exchange in that chat, in the same shape as a finished answer. Also used to fetch later pages.

## Errors
`{"error": "limit", "message": "Daily limit reached"}` with codes `auth`, `limit`, `bad_request`, `upstream`. Messages must fit on two watch lines (about 40 characters).

## Prompt requirements
- Answer directly in about 40 words of plain text. No markdown, emoji or preamble.
- Expect terse, misspelled input from a tiny keyboard and infer the meaning. If it is truly ambiguous, answer the likeliest reading.
- `more`: up to about 150 words, split into pages by the server.
- Send only recent turns as history, to keep cost and delay down.
