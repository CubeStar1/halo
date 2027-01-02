<p align="center">
  <img src="docs/images/banner.png" alt="Halo, an AI chat app for your Garmin watch, shown on three watch screens" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Garmin-Forerunner_265-141210?style=flat-square" alt="Works on the Garmin Forerunner 265">
  <img src="https://img.shields.io/badge/Connect_IQ-Monkey_C-141210?style=flat-square" alt="Connect IQ app in Monkey C">
  <img src="https://img.shields.io/badge/Python-3.13-141210?style=flat-square&logo=python&logoColor=white" alt="Python 3.13">
  <img src="https://img.shields.io/badge/FastAPI-Pydantic_AI-141210?style=flat-square&logo=fastapi&logoColor=white" alt="FastAPI and Pydantic AI">
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#put-it-on-your-watch">Put it on your watch</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#switch-models">Switch models</a> ·
  <a href="#controls">Controls</a>
</p>

Halo is a general AI chat app that runs on a Garmin watch. You type on the watch, a small server asks the model you choose, and the answer comes back formatted for a round screen.

<p align="center">
  <img src="docs/images/demo.gif" alt="Typing a question on the watch, reading the answer, tapping a suggested follow-up and scrolling back through the chat" width="360">
</p>

## What it does

- **Type like you mean it.** A full QWERTY keyboard, or bigger keys with three letters each. The model is told to expect typos.
- **Read real answers.** Bold, lists, headings, `inline code` and code blocks, with smooth touch scrolling.
- **Hold a conversation.** Reply, tap a question the model suggests, or "Tell me more" or "Shorter", and scroll back through earlier questions.
- **Choose the length.** Short, medium or long answers, set from the home screen.
- **Use any provider.** OpenAI, Anthropic and Google are ready to go. Switching is one line in a settings file.
- **Keep your data close.** Chats are in a small database in your own Turso account, and your API key never goes on the watch. Questions do go to the model provider you pick.
- **Ask for almost nothing.** The only watch permission is internet access. Halo does not read health or activity data.

<p align="center">
  <img src="docs/images/tour.png" alt="Nine screens: home, full keyboard, three-letter keyboard, a formatted answer, waiting for an answer, a long chat, suggested follow-ups, answer length and saved chats" width="100%">
</p>

## How it works

<p align="center">
  <img src="docs/images/how-it-works.png" alt="A question goes from the watch to the phone, to the server on Vercel, and on to the model" width="100%">
</p>

The answer comes back the same way. If the model is slow, the server hands the watch a ticket and the watch checks back every two seconds, so a dropped connection does not mean asking twice.

## Quick start

This gets Halo running in Garmin's simulator, with no watch needed. The build script is for **Windows**.

**You need**

- [Garmin's Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/), with the Forerunner 265 device files
- Java, which the SDK's compiler uses
- [uv](https://docs.astral.sh/uv/), which also installs the right Python
- An API key from OpenAI, Anthropic or Google

**1. Get the code**

```powershell
git clone https://github.com/CubeStar1/halo.git
cd halo
```

**2. Add your keys**

```powershell
copy server\.env.example server\.env
copy watch\Secrets.example.txt watch\source\Secrets.mc
```

Make a watch token, which is the password the watch uses to reach your server:

```powershell
uv run python -c "import secrets; print(secrets.token_urlsafe(24))"
```

- In `server\.env`, set `OPENAI_API_KEY` and `WATCH_TOKEN`.
- In `watch\source\Secrets.mc`, set the same `WATCH_TOKEN`.

You also need a Garmin developer key saved as `developer_key` in the main folder. In VS Code, install the Monkey C extension and run **Monkey C: Generate a Developer Key**. Keep a backup of it.

**3. Start the server**

```powershell
cd server
uv run run.py
```

**4. Open the watch app**, in a second window

```powershell
cd watch
uv run run.py --local
```

The simulator opens on Halo's glance. Press DOWN, then START, and ask something.

## Put it on your watch

The watch needs a server with a public HTTPS address. Halo's runs on [Vercel](https://vercel.com/), with chats in [Turso](https://turso.tech/): follow "Deploy" in [server/README.md](server/README.md), and put the address it prints in `watch\server_url.txt`. Then build:

```powershell
cd watch
uv run run.py --watch
```

Connect the watch by USB and copy `watch\bin\halo-watch.prg` into its `GARMIN\Apps` folder.

**[Full guide, with troubleshooting →](docs/run-on-watch.md)**

> [!IMPORTANT]
> The server is on the public internet, protected only by the watch token. Set a spending limit with your model provider, and do not share your `.prg` file, because the token is inside it.

## Switch models

Set `MODEL` in `server\.env` and add that provider's key:

| Provider | `MODEL` | Key |
|---|---|---|
| OpenAI (default) | `openai:gpt-6-luna` | `OPENAI_API_KEY` |
| Anthropic | `anthropic:claude-haiku-5-5` | `ANTHROPIC_API_KEY` |
| Google | `google:<model name>` | `GOOGLE_API_KEY` |

Restart the server afterwards. The watch app does not change. [Pydantic AI](https://ai.pydantic.dev/) supports more providers; add the matching extra with `uv add`.

## Controls

| | Touch | Buttons |
|---|---|---|
| Scroll | Drag or flick | UP and DOWN |
| Choose | Tap | START |
| Follow up on an answer | Tap the reply button | START |
| Delete a chat | Hold it in the Chats list | Hold UP |
| Go back | Swipe right | BACK |
| Punctuation | Tap space again: `. , ? ! ' -` | |

## Project layout

```
server/   FastAPI server: the API, model calls, database and tests
watch/    Connect IQ app in Monkey C, fonts, icons and the build script
docs/     Watch guide, API reference and design spec
design/   Original mockups, explorations and fonts
```

Run the server's tests with `uv run pytest` in `server`. The API is described in [docs/api.md](docs/api.md) and the screens in [docs/design.md](docs/design.md).

## Good to know

- Halo is made for the Forerunner 265 (416 x 416). Other watches need layout work first.
- The first question after a break takes a few seconds longer, while the server starts.
- The fonts cover Latin letters, so answers in other scripts are written in Latin letters.
- Answers appear all at once rather than word by word.

## License

The code is under the [MIT License](LICENSE). The fonts in `design/fonts` keep their own licences, included beside them.

## Credits

Set in [Newsreader](https://github.com/productiontype/Newsreader), [Inter](https://github.com/rsms/inter) and [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), all under the SIL Open Font License.

Halo is a personal project. It is not made or endorsed by Garmin, OpenAI, Anthropic or Google.
