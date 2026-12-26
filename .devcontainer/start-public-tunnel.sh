#!/bin/bash
# Codespaces lifecycle hook: start the Debian desktop and a public quick tunnel,
# then publish the tunnel URL to public-url.txt in the repository.
set -u

PORT="${PORT:-10000}"
REPO_SLUG="${GITHUB_REPOSITORY:-yellowworldtotmu/debian-browser-vm}"
LOG_DIR="/tmp/debian-vm"
URL_FILE="public-url.txt"
mkdir -p "$LOG_DIR"

# 1. Start the XFCE desktop and websockify if they are not already running.
if ! curl -fsS -o /dev/null "http://127.0.0.1:${PORT}/vnc.html" 2>/dev/null; then
    nohup /usr/local/bin/start-desktop >"$LOG_DIR/desktop.log" 2>&1 </dev/null &
    for _ in $(seq 1 90); do
        if curl -fsS -o /dev/null "http://127.0.0.1:${PORT}/vnc.html" 2>/dev/null; then
            break
        fi
        sleep 1
    done
fi

if ! curl -fsS -o /dev/null "http://127.0.0.1:${PORT}/vnc.html" 2>/dev/null; then
    echo "Desktop did not start on port ${PORT}; see $LOG_DIR/desktop.log" >&2
    tail -n 40 "$LOG_DIR/desktop.log" >&2 || true
    exit 1
fi

# 2. Start a Cloudflare quick tunnel (public HTTPS + WebSocket, no account needed).
if ! pgrep -f "cloudflared tunnel --no-autoupdate" >/dev/null 2>&1; then
    nohup cloudflared tunnel --no-autoupdate --protocol http2 \
        --url "http://127.0.0.1:${PORT}" \
        >"$LOG_DIR/cloudflared.log" 2>&1 </dev/null &
fi

URL=""
for _ in $(seq 1 90); do
    URL="$(grep -oE 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' "$LOG_DIR/cloudflared.log" 2>/dev/null | head -n1 || true)"
    if [ -n "$URL" ]; then
        break
    fi
    sleep 1
done

if [ -z "$URL" ]; then
    echo "Cloudflare quick tunnel did not return a URL" >&2
    tail -n 40 "$LOG_DIR/cloudflared.log" >&2 || true
    exit 1
fi

printf '%s\n' "$URL" >"$LOG_DIR/public-url.txt"

# 3. Save the URL in the repository so it can be read outside the Codespace.
if [ -n "${GITHUB_TOKEN:-}" ]; then
    API_URL="https://api.github.com/repos/${REPO_SLUG}/contents/${URL_FILE}"
    API_HEADERS=(-H "Authorization: Bearer ${GITHUB_TOKEN}" -H "Accept: application/vnd.github+json")
    SHA="$(curl -fsS "${API_HEADERS[@]}" "$API_URL" 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin).get("sha",""))' 2>/dev/null || true)"
    CONTENT="$(printf '%s\n' "$URL" | base64 -w0)"
    BODY="{\"message\":\"Update Codespaces public tunnel URL\",\"content\":\"${CONTENT}\",\"branch\":\"main\""
    if [ -n "$SHA" ]; then
        BODY="${BODY},\"sha\":\"${SHA}\""
    fi
    BODY="${BODY}}"
    curl -fsS -X PUT "${API_HEADERS[@]}" "$API_URL" -d "$BODY" \
        >"$LOG_DIR/publish.log" 2>&1 || true
fi

echo "Debian browser VM is live at: $URL"
