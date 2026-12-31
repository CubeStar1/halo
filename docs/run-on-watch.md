# Run Halo on the watch

The watch talks to your phone, and the phone talks to the server on Cloudflare:

Watch -> Garmin Connect on the phone -> server on Cloudflare -> OpenAI

Your PC is only needed to build the app and copy it over.

Confirmed working on a Forerunner 265 on 2026-12-31, with the server on a PC behind ngrok.

## First time

You need:

- The server deployed: see "Deploy" in [server/README.md](../server/README.md)
- `watch/source/Secrets.mc` with the same `WATCH_TOKEN` as the server (copy it from `watch/Secrets.example.txt`)
- The watch paired with Garmin Connect on your phone

### 1. Set the server address

Create `watch/server_url.txt` holding only the address that `deploy` printed, such as `https://halo.your-name.workers.dev`. Git ignores this file.

### 2. Build the watch app

```powershell
cd watch
uv run run.py --watch
```

This creates `watch/bin/halo-watch.prg`. Do not use `halo.prg`, which is for the simulator and only works on the PC.

### 3. Copy it to the watch

1. Connect the watch to the PC with its USB cable.
2. In File Explorer, open the watch, then `Internal Storage`, then `GARMIN`, then `Apps`.
3. Copy `halo-watch.prg` into `Apps`, beside the folders already there. Leave everything else alone.
4. Unplug the watch and give it a moment to install the app.

### 4. Open it

1. Check that the phone is nearby, with Bluetooth and internet on and Garmin Connect open.
2. On the watch, press START and choose Halo from the list.
3. Ask something.

To open Halo from the glances as well, scroll to the end of the glance list on the watch and add it there.

## Later

You only need to build and copy again when the watch app, the server address or the watch token changes. Changes to the server only need a deploy.

## If something goes wrong

| Watch shows | Likely cause |
|---|---|
| No phone nearby | Bluetooth is off, the phone is too far away, or Garmin Connect is closed |
| Can't connect, with a number | The address in `server_url.txt` is wrong or has changed, or the phone has no internet. Fix it, then repeat steps 2 and 3 |
| Hit a snag: Watch token not accepted | `WATCH_TOKEN` differs between the Cloudflare secret and `watch/source/Secrets.mc`. Fix it, then repeat steps 2 and 3 |
| Hit a snag: Couldn't get an answer | The server could not get a reply from OpenAI. To see why, run `npx wrangler tail` in `server` and ask again |
| Errors that come and go | The server may be over the free plan's processing limit. `npx wrangler tail` shows `exceededCpu` |
| The watch is missing from File Explorer | Set USB Mode to MTP in the watch's system settings, restart the watch and plug it in again. Try another port or cable if it still does not appear |
| Halo is not in the app list | The file is not in `GARMIN/Apps`, or the watch is still installing it |

To check the server without the watch, open its address with `/v1/chats` added to the end in your phone's browser. You should see "Watch token not accepted". That means the phone can reach the server.

## Use a server on your PC instead

1. Move or rename `watch/server_url.txt`.
2. In `server`, run `uv run run.py`.
3. In another window, run `ngrok http 8000`.
4. Repeat steps 2 and 3 above. The build finds the ngrok address by itself.

ngrok's address usually changes when it restarts, which means building and copying again. Press Ctrl+C in its window when you finish, because its address is public.
