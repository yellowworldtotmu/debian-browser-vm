#!/bin/bash
# Start a Debian XFCE desktop on a virtual X display and expose it through noVNC.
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

mkdir -p "$XDG_RUNTIME_DIR" /tmp/.X11-unix "$XDG_CACHE_HOME" "$XDG_DATA_HOME"
chmod 700 "$XDG_RUNTIME_DIR"
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1

VNC_PID=""
SESSION_PID=""
WS_PID=""
DBUS_PID=""

cleanup() {
    set +e
    for pid in "$WS_PID" "$SESSION_PID" "$VNC_PID"; do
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
    >/tmp/xvnc.log 2>&1 &
VNC_PID=$!

for _ in $(seq 1 100); do
    if [ -S /tmp/.X11-unix/X1 ]; then
        break
    fi
    if ! kill -0 "$VNC_PID" 2>/dev/null; then
        echo "[debian-vm] Xvnc failed to start:" >&2
        cat /tmp/xvnc.log >&2 || true
        exit 1
    fi
    sleep 0.1
done

if [ ! -S /tmp/.X11-unix/X1 ]; then
    echo "[debian-vm] Xvnc socket did not appear" >&2
    cat /tmp/xvnc.log >&2 || true
    exit 1
fi

# One D-Bus session bus is shared by XFCE and all applications in the desktop.
eval "$(dbus-launch --sh-syntax)"
DBUS_PID="${DBUS_SESSION_BUS_PID:-}"

echo "[debian-vm] starting XFCE session"
startxfce4 >/tmp/xfce.log 2>&1 &
SESSION_PID=$!

echo "[debian-vm] starting noVNC on 0.0.0.0:${PORT}"
websockify --web=/usr/share/novnc "0.0.0.0:${PORT}" 127.0.0.1:5901 >/tmp/websockify.log 2>&1 &
WS_PID=$!

# Exit (and let Render restart the service) if any core process stops.
wait -n "$VNC_PID" "$SESSION_PID" "$WS_PID" || true
echo "[debian-vm] a core process exited; shutting down"
