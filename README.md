# Mac Mini — Ollama installer

`install.sh` installs **Ollama** + the **`gemma4:e4b`** model on a Mac Mini, then
sends an [ntfy](https://ntfy.sh) push with the machine's **local IP** and (when
configured) an **ngrok public URL**, so you can reach the Ollama API remotely.

Subscribe to the topic to receive the pings: **https://ntfy.sh/tims-mac-mini-ntfy**
(open in a browser, or add the topic in the ntfy phone app).

## Run on the Mac Mini

```bash
# Optional: enable the public ngrok tunnel (free token at https://dashboard.ngrok.com)
export NGROK_AUTHTOKEN=your-token-here

bash install.sh
```

Without `NGROK_AUTHTOKEN` the script still installs Ollama, pulls the model,
detects the local IP, and notifies — it just skips the ngrok tunnel.

## Test the flow without a Mac (Docker)

```bash
cp .env.example .env      # then put your ngrok token in .env (optional)
docker compose up --build
```

Runs the **same script** on Linux in `TEST_MODE`: it skips the Ollama install,
model pull, and the macOS-specific commands, but **really** detects the IP and
**really** sends the ntfy notification. If `.env` contains an `NGROK_AUTHTOKEN`,
it also opens a **real ngrok tunnel** and includes the live public URL in the
notification (the tunnel has no backend in the test since Ollama isn't running,
but it proves the ngrok wiring works). Leave the token blank to skip ngrok.

> `.env` is gitignored — your token never gets committed.

## Configuration (environment variables)

| Variable          | Default              | Purpose                                              |
| ----------------- | -------------------- | ---------------------------------------------------- |
| `OLLAMA_MODEL`    | `gemma4:e4b`         | Model to pull.                                       |
| `OLLAMA_PORT`     | `11434`              | Ollama API port (also what ngrok tunnels).           |
| `NTFY_TOPIC`      | `tims-mac-mini-ntfy` | ntfy topic to publish to.                            |
| `NTFY_SERVER`     | `https://ntfy.sh`    | ntfy server.                                         |
| `NGROK_AUTHTOKEN` | _(empty)_            | If set, starts an ngrok tunnel and reports its URL.  |
| `TEST_MODE`       | `0`                  | `1` skips the heavy steps (used by the Docker test). |

## Notes / not-yet-done

- The notification is **one-shot**. A Mac reboot changes the local IP and the
  ngrok URL, so a future step would be a LaunchAgent that re-runs the notify on
  boot. Not implemented yet.
- ngrok requires a (free) account token before the tunnel works.
