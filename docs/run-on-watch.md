# Run Halo on the watch

The watch talks to your phone, the phone talks to ngrok, and ngrok passes requests to the server on your PC:

Watch -> Garmin Connect on the phone -> ngrok -> server on your PC -> OpenAI

So the PC, the server and ngrok must all be running whenever you use Halo.

Confirmed working on a Forerunner 265 on 2026-12-31.

## First time

You need:

- `server/.env` filled in, including `OPENAI_API_KEY` and `WATCH_TOKEN`
- `watch/source/Secrets.mc` with the same `WATCH_TOKEN` (copy it from `watch/Secrets.example.txt`)
- ngrok signed in
- The watch paired with Garmin Connect on your phone

### 1. Start the server

In a PowerShell window:

```powershell
cd server
uv run run.py
```

### 2. Start the tunnel

In a second window:

```powershell
ngrok http 8000
```

Leave both windows open.

### 3. Build the watch app

In a third window:

```powershell
cd watch
uv run run.py --watch
```

This finds the ngrok address by itself and creates `watch/bin/halo-watch.prg`.

Use `halo-watch.prg`, not `halo.prg`. The second one is for the simulator and cannot reach your PC from the watch.

### 4. Copy it to the watch

1. Connect the watch to the PC with its USB cable.
2. In File Explorer, open the watch, then `Internal Storage`, then `GARMIN`, then `Apps`.
3. Copy `halo-watch.prg` into `Apps`, beside the folders already there. Leave everything else alone.
4. Unplug the watch and give it a moment to install the app.

### 5. Open it

1. Check that the phone is nearby, with Bluetooth and internet on and Garmin Connect open.
2. On the watch, press START and choose Halo from the list.
3. Ask something.

To open Halo from the glances as well, scroll to the end of the glance list on the watch and add it there.

## Next time

Start the server and ngrok again (steps 1 and 2).

**ngrok's address usually changes when it restarts**, and the address is built into the watch app. If it changed, repeat steps 3 and 4 too, replacing the old file.

### Avoid rebuilding every time

If your ngrok account has a fixed domain (look under Domains in the ngrok dashboard), start the tunnel with it:

```powershell
ngrok http 8000 --url https://your-name.ngrok-free.app
```

Do steps 3 and 4 once more. After that, you only need to copy the app again when the app itself changes.

## If something goes wrong

| Watch shows | Likely cause |
|---|---|
| No phone nearby | Bluetooth is off, the phone is too far away, or Garmin Connect is closed |
| Can't connect, with a number | The server or ngrok is not running, or the ngrok address changed. Restart them, then repeat steps 3 and 4 |
| Hit a snag: Watch token not accepted | `WATCH_TOKEN` differs between `server/.env` and `watch/source/Secrets.mc`. Fix it, then repeat steps 3 and 4 |
| Hit a snag: Couldn't get an answer | The server could not get a reply from OpenAI. The reason is in the server window |
| The watch is missing from File Explorer | Set USB Mode to MTP in the watch's system settings, restart the watch and plug it in again. Try another port or cable if it still does not appear |
| Halo is not in the app list | The file is not in `GARMIN/Apps`, or the watch is still installing it |

To check the tunnel without the watch, open the ngrok address with `/v1/chats` added to the end in your phone's browser. After ngrok's warning page you should see "Watch token not accepted". That means the phone can reach the server.

## When you finish

Press Ctrl+C in the ngrok window. While it runs, its address is public and only the watch token protects it.
