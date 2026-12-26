#!/bin/bash
# Start a Debian XFCE desktop on a virtual X display and expose it through noVNC.
# When ENABLE_TUNNEL=1, also start a Cloudflare quick tunnel and write its URL
# to /tmp/debian-vm/public-url.txt.
set -euo pipefail

export HOME=/root
export USER=root
export LOGNAME=root
export DISPLAY=:1
export XDG_RUNTIME_DIR=/tmp/runtime-root
export XDG_CONFIG_HOME=/root/.config
export XDG_CACHE_HOME=/root/.cache
export XDG_DATA_HOME=/root/.local/share
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
export LIBGL_ALWAYS_SOFTWARE=1

PORT="${PORT:-10000}"
GEOMETRY="${SCREEN_GEOMETRY:-1366x768}"
LOG_DIR=/tmp/debian-vm

mkdir -p "$LOG_DIR" "$XDG_RUNTIME_DIR" /tmp/.X11-unix "$XDG_CACHE_HOME" "$XDG_DATA_HOME"
chmod 700 "$XDG_RUNTIME_DIR"
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 "$LOG_DIR/public-url.txt"

VNC_PID=""
SESSION_PID=""
WS_PID=""
TUNNEL_PID=""
DBUS_PID=""

cleanup() {
    set +e
    for pid in "$TUNNEL_PID" "$WS_PID" "$SESSION_PID" "$VNC_PID"; do
        if [ -n "$pid" ]; then
            kill "$pid" 2>/dev/null || true
        fi
    done
    if [ -n "$DBUS_PID" ]; then
        kill "$DBUS_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT TERM INT

echo "[debian-vm] starting TigerVNC X server on :1 (${GEOMETRY})"
Xvnc :1 \
    -geometry "$GEOMETRY" \
    -depth 24 \
    -rfbport 5901 \
    -SecurityTypes None \
    -AlwaysShared \
    -AcceptKeyEvents \
    -AcceptPointerEvents \
    -AcceptCutText \
    -SendCutText \
    >"$LOG_DIR/xvnc.log" 2>&1 &
VNC_PID=$!

for _ in $(seq 1 100); do
    if [ -S /tmp/.X11-unix/X1 ]; then
        break
    fi
    if ! kill -0 "$VNC_PID" 2>/dev/null; then
        echo "[debian-vm] Xvnc failed to start:" >&2
        cat "$LOG_DIR/xvnc.log" >&2 || true
        exit 1
    fi
    sleep 0.1
done

if [ ! -S /tmp/.X11-unix/X1 ]; then
    echo "[debian-vm] Xvnc socket did not appear" >&2
    cat "$LOG_DIR/xvnc.log" >&2 || true
    exit 1
fi

# One D-Bus session bus is shared by XFCE and all applications in the desktop.
eval "$(dbus-launch --sh-syntax)"
DBUS_PID="${DBUS_SESSION_BUS_PID:-}"

echo "[debian-vm] starting XFCE session"
startxfce4 >"$LOG_DIR/xfce.log" 2>&1 &
SESSION_PID=$!

echo "[debian-vm] starting noVNC on 0.0.0.0:${PORT}"
websockify --web=/usr/share/novnc "0.0.0.0:${PORT}" 127.0.0.1:5901 >"$LOG_DIR/websockify.log" 2>&1 &
WS_PID=$!

CORE_PIDS=("$VNC_PID" "$SESSION_PID" "$WS_PID")

if [ "${ENABLE_TUNNEL:-0}" = "1" ] && command -v cloudflared >/dev/null 2>&1; then
    echo "[debian-vm] starting Cloudflare quick tunnel"
    cloudflared tunnel --no-autoupdate --protocol http2 \
        --url "http://127.0.0.1:${PORT}" >"$LOG_DIR/cloudflared.log" 2>&1 &
    TUNNEL_PID=$!
    for _ in $(seq 1 90); do
        TUNNEL_URL="$(grep -oE 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' "$LOG_DIR/cloudflared.log" 2>/dev/null | head -n1 || true)"
        if [ -n "$TUNNEL_URL" ]; then
            printf '%s\n' "$TUNNEL_URL" >"$LOG_DIR/public-url.txt"
            echo "[debian-vm] public URL: $TUNNEL_URL"
            break
        fi
        if ! kill -0 "$TUNNEL_PID" 2>/dev/null; then
            echo "[debian-vm] cloudflared exited before publishing a URL" >&2
            cat "$LOG_DIR/cloudflared.log" >&2 || true
            break
        fi
        sleep 1
    done
    CORE_PIDS+=("$TUNNEL_PID")
fi

# Exit (and let the container platform restart the service) if any core process stops.
wait -n "${CORE_PIDS[@]}" || true
echo "[debian-vm] a core process exited; shutting down"
