#!/bin/bash
# Codespaces post-start hook: once the desktop and tunnel are up, publish the
# public tunnel URL and a short status report to the repository.
set -u

REPO_SLUG="${GITHUB_REPOSITORY:-yellowworldtotmu/debian-browser-vm}"
LOG_DIR="/tmp/debian-vm"
URL_FILE="$LOG_DIR/public-url.txt"
mkdir -p "$LOG_DIR"

for _ in $(seq 1 120); do
    if [ -s "$URL_FILE" ]; then
        break
    fi
    sleep 1
done

URL=""
if [ -s "$URL_FILE" ]; then
    URL="$(tr -d '\r\n' < "$URL_FILE")"
fi

DESKTOP_CODE="$(curl -sS -m 10 -o /dev/null -w '%{http_code}' \
    "http://127.0.0.1:${PORT:-10000}/vnc.html" 2>/dev/null || true)"

DIAG="$LOG_DIR/status.txt"
{
    echo "updated_at=$(date -u +%FT%TZ)"
    echo "codespace=${CODESPACE_NAME:-unknown}"
    echo "desktop_http=${DESKTOP_CODE:-none}"
    echo "public_url=${URL:-none}"
    echo "--- processes"
    ps -eo pid,comm,args 2>/dev/null \
        | grep -E 'Xvnc|xfce4-session|websockify|cloudflared|start-desktop' \
        | grep -v grep || true
    echo "--- xvnc.log"
    tail -n 20 "$LOG_DIR/xvnc.log" 2>/dev/null || true
    echo "--- xfce.log"
    tail -n 30 "$LOG_DIR/xfce.log" 2>/dev/null || true
    echo "--- websockify.log"
    tail -n 20 "$LOG_DIR/websockify.log" 2>/dev/null || true
    echo "--- cloudflared.log"
    tail -n 60 "$LOG_DIR/cloudflared.log" 2>/dev/null || true
} >"$DIAG" 2>&1

publish_file() {
    local path="$1"
    local local_file="$2"
    [ -n "${GITHUB_TOKEN:-}" ] || return 0

    local api="https://api.github.com/repos/${REPO_SLUG}/contents/${path}"
    local sha content body
    sha="$(curl -fsS \
        -H "Authorization: Bearer ${GITHUB_TOKEN}" \
        -H "Accept: application/vnd.github+json" \
        "$api" 2>/dev/null \
        | python3 -c 'import json,sys; print(json.load(sys.stdin).get("sha",""))' 2>/dev/null || true)"
    content="$(base64 -w0 <"$local_file")"
    body="{\"message\":\"Update Codespace ${path}\",\"content\":\"${content}\",\"branch\":\"main\""
    if [ -n "$sha" ]; then
        body="${body},\"sha\":\"${sha}\""
    fi
    body="${body}}"
    curl -fsS -X PUT \
        -H "Authorization: Bearer ${GITHUB_TOKEN}" \
        -H "Accept: application/vnd.github+json" \
        "$api" -d "$body" >/dev/null 2>&1 || true
}

publish_file "codespace-status.txt" "$DIAG"
if [ -n "$URL" ]; then
    publish_file "public-url.txt" "$URL_FILE"
fi

echo "Published URL: ${URL:-none} (desktop HTTP ${DESKTOP_CODE:-none})"
