#!/usr/bin/env bash
#
# install.sh — Install Ollama + the gemma4:e4b model, then notify (via ntfy)
# this machine's local IP address and ngrok public URL.
#
# Target: a Mac Mini (macOS). It also runs on Linux, which is how the Docker
# test harness exercises it — the script detects the OS and adapts.
#
# TEST_MODE controls how much actually runs:
#   0  full real run (default on the Mac Mini): install + serve + pull, no smoke test
#   1  light test: skip install/serve/pull (fast); IP + ntfy (+ ngrok) are real
#   2  deep test: real install + serve + model pull, PLUS an inference smoke test
#      that proves the model actually responds. True end-to-end (on Linux/Docker).

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration (override any of these via environment variables)
# ---------------------------------------------------------------------------
OLLAMA_MODEL="${OLLAMA_MODEL:-gemma4:e4b}"
OLLAMA_PORT="${OLLAMA_PORT:-11434}"
NTFY_SERVER="${NTFY_SERVER:-https://ntfy.sh}"
NTFY_TOPIC="${NTFY_TOPIC:-tims-mac-mini-ntfy}"
NGROK_AUTHTOKEN="${NGROK_AUTHTOKEN:-}"   # empty => ngrok tunnel is skipped
TEST_MODE="${TEST_MODE:-0}"

# ---------------------------------------------------------------------------
# Small logging helpers
# ---------------------------------------------------------------------------
log()  { printf '[install] %s\n' "$*"; }
warn() { printf '[warn]    %s\n' "$*" >&2; }
die()  { printf '[error]   %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# OS detection
# ---------------------------------------------------------------------------
detect_os() {
  case "$(uname -s)" in
    Darwin) echo "macos" ;;
    Linux)  echo "linux" ;;
    *)      die "Unsupported OS: $(uname -s)" ;;
  esac
}

# ---------------------------------------------------------------------------
# Step 1: install Ollama (idempotent)
# ---------------------------------------------------------------------------
install_ollama() {
  if [ "$TEST_MODE" = "1" ]; then
    log "[test] skipping Ollama install"
    return
  fi
  if command -v ollama >/dev/null 2>&1; then
    log "Ollama already installed; skipping install."
    return
  fi
  case "$OS" in
    macos)
      command -v brew >/dev/null 2>&1 \
        || die "Homebrew not found. Install it from https://brew.sh and re-run (or install Ollama from https://ollama.com/download)."
      log "Installing Ollama via Homebrew..."
      brew install ollama
      ;;
    linux)
      log "Installing Ollama via the official install script..."
      curl -fsSL https://ollama.com/install.sh | sh
      ;;
  esac
}

# ---------------------------------------------------------------------------
# Step 2: make sure the Ollama server is running
# ---------------------------------------------------------------------------
ollama_up() {
  curl -fsS "http://127.0.0.1:${OLLAMA_PORT}/api/version" >/dev/null 2>&1
}

start_ollama() {
  if [ "$TEST_MODE" = "1" ]; then
    log "[test] skipping Ollama server start"
    return
  fi
  if ollama_up; then
    log "Ollama server already running."
    return
  fi
  log "Starting Ollama server..."
  case "$OS" in
    macos)
      # brew services keeps it running across reboots; fall back to a plain bg process.
      if ! brew services start ollama >/dev/null 2>&1; then
        nohup ollama serve >/tmp/ollama.log 2>&1 &
      fi
      ;;
    linux)
      nohup ollama serve >/tmp/ollama.log 2>&1 &
      ;;
  esac
  for _ in $(seq 1 30); do
    ollama_up && { log "Ollama server is up."; return; }
    sleep 1
  done
  die "Ollama server did not become ready in time. Check /tmp/ollama.log"
}

# ---------------------------------------------------------------------------
# Step 3: pull the model
# ---------------------------------------------------------------------------
pull_model() {
  if [ "$TEST_MODE" = "1" ]; then
    log "[test] skipping model pull ($OLLAMA_MODEL)"
    return
  fi
  log "Pulling model: $OLLAMA_MODEL (this can take a while)..."
  ollama pull "$OLLAMA_MODEL"
}

# ---------------------------------------------------------------------------
# Step 3b (deep test only): prove the model actually responds to a prompt.
# ---------------------------------------------------------------------------
smoke_test() {
  [ "$TEST_MODE" = "2" ] || return 0
  log "[deep test] Sending a test prompt to $OLLAMA_MODEL ..."
  local resp
  resp="$(curl -fsS --max-time 300 "http://127.0.0.1:${OLLAMA_PORT}/api/generate" \
            -d "{\"model\":\"${OLLAMA_MODEL}\",\"prompt\":\"Reply with one word: pong\",\"stream\":false,\"options\":{\"num_predict\":16}}" \
            2>/dev/null | grep -o '"response":"[^"]*"' | head -1 | sed 's/"response":"//; s/"$//')"
  if [ -n "$resp" ]; then
    log "[deep test] Model replied: ${resp}"
  else
    die "[deep test] Model did not return a response — the install is NOT verified."
  fi
}

# ---------------------------------------------------------------------------
# Step 4: detect this machine's LAN IP address
# ---------------------------------------------------------------------------
detect_local_ip() {
  local ip=""
  case "$OS" in
    macos)
      local iface
      iface="$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')"
      [ -n "$iface" ] && ip="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
      if [ -z "$ip" ]; then
        for i in en0 en1 en2; do
          ip="$(ipconfig getifaddr "$i" 2>/dev/null || true)"
          [ -n "$ip" ] && break
        done
      fi
      ;;
    linux)
      ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
      [ -z "$ip" ] && ip="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1)"
      ;;
  esac
  echo "$ip"
}

# ---------------------------------------------------------------------------
# Step 5: start an ngrok tunnel to the Ollama port and return its public URL.
# Skipped unless NGROK_AUTHTOKEN is set (you don't have a token yet).
# ---------------------------------------------------------------------------
start_ngrok() {
  if [ -z "$NGROK_AUTHTOKEN" ]; then
    warn "NGROK_AUTHTOKEN not set — skipping ngrok tunnel (no public URL)."
    return 0
  fi
  if ! command -v ngrok >/dev/null 2>&1; then
    warn "ngrok is not installed — skipping tunnel. Install from https://ngrok.com/download"
    return 0
  fi
  ngrok config add-authtoken "$NGROK_AUTHTOKEN" >/dev/null 2>&1 || true
  log "Starting ngrok tunnel to port ${OLLAMA_PORT}..." >&2
  nohup ngrok http "$OLLAMA_PORT" >/tmp/ngrok.log 2>&1 &
  local url=""
  for _ in $(seq 1 15); do
    # ngrok exposes a local API listing active tunnels.
    url="$(curl -fsS http://127.0.0.1:4040/api/tunnels 2>/dev/null \
            | grep -o '"public_url":"https:[^"]*"' | head -1 \
            | sed 's/.*"public_url":"//; s/"$//')"
    [ -n "$url" ] && break
    sleep 1
  done
  [ -z "$url" ] && warn "Could not read ngrok public URL from its local API."
  echo "$url"
}

# ---------------------------------------------------------------------------
# Step 6: send the ntfy notification
# ---------------------------------------------------------------------------
notify() {
  local ip="$1" url="$2"
  local public_line
  if [ -n "$url" ]; then
    public_line="Public: ${url}"
  else
    public_line="Public: (ngrok not configured)"
  fi
  local body
  body="$(printf 'Ollama is ready.\nModel:  %s\nLocal:  http://%s:%s\n%s' \
            "$OLLAMA_MODEL" "${ip:-unknown}" "$OLLAMA_PORT" "$public_line")"
  log "Sending ntfy notification to ${NTFY_SERVER}/${NTFY_TOPIC} ..."
  if curl -fsS \
       -H "Title: Mac Mini — Ollama ready" \
       -H "Tags: white_check_mark,computer" \
       -d "$body" \
       "${NTFY_SERVER}/${NTFY_TOPIC}" >/dev/null; then
    log "Notification sent."
  else
    warn "Failed to send ntfy notification."
  fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
  OS="$(detect_os)"
  log "Detected OS: $OS"
  case "$TEST_MODE" in
    1) log "Running in TEST_MODE=1 (light — install/serve/pull skipped)." ;;
    2) log "Running in TEST_MODE=2 (deep — real install, pull, and smoke test)." ;;
  esac

  install_ollama
  start_ollama
  pull_model
  smoke_test

  local ip url
  ip="$(detect_local_ip)"
  log "Local IP: ${ip:-<none found>}"
  url="$(start_ngrok)"

  notify "$ip" "$url"
  log "Done."
}

main "$@"
