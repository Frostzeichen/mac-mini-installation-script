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

Runs the **same script** on Linux. There are two depths:

```bash
docker compose up --build                 # light test  (TEST_MODE=1, default)
TEST_MODE=2 docker compose up --build      # deep test   (real install + model pull)
```

- **Light (`TEST_MODE=1`)** — skips the Ollama install, model pull, and the
  macOS-specific commands, but **really** detects the IP and **really** sends
  the ntfy notification. If `.env` has an `NGROK_AUTHTOKEN` it also opens a
  **real ngrok tunnel** and reports the live URL. Runs in seconds.
- **Deep (`TEST_MODE=2`)** — actually installs Ollama, starts the server, pulls
  the full **9.6 GB `gemma4:e4b`**, and runs an inference smoke test that fails
  the run unless the model genuinely replies. True end-to-end (on Linux). The
  model is cached in a named volume so re-runs don't re-download it.

> `.env` is gitignored — your token never gets committed.

## Configuration (environment variables)

| Variable          | Default              | Purpose                                              |
| ----------------- | -------------------- | ---------------------------------------------------- |
| `OLLAMA_MODEL`    | `gemma4:e4b`         | Model to pull.                                       |
| `OLLAMA_PORT`     | `11434`              | Ollama API port (also what ngrok tunnels).           |
| `NTFY_TOPIC`      | `tims-mac-mini-ntfy` | ntfy topic to publish to.                            |
| `NTFY_SERVER`     | `https://ntfy.sh`    | ntfy server.                                         |
| `NGROK_AUTHTOKEN` | _(empty)_            | If set, starts an ngrok tunnel and reports its URL.  |
| `TEST_MODE`       | `0`                  | `0` real run (Mac) · `1` light test (skip heavy steps) · `2` deep test (real install + pull + smoke test). |

## Notes / not-yet-done

- The notification is **one-shot**. A Mac reboot changes the local IP and the
  ngrok URL, so a future step would be a LaunchAgent that re-runs the notify on
  boot. Not implemented yet.
- ngrok requires a (free) account token before the tunnel works.
