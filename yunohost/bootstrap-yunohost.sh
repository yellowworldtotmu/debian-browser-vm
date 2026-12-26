#!/bin/bash
# Install YunoHost (first run) and start it inside this Debian 12 container.
# Works from /opt/ynh-shim in the image, or as a single downloaded script.
set -uo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DEBIAN_FRONTEND=noninteractive
export HOME=/root

BASE_URL="${YNH_BASE_URL:-https://raw.githubusercontent.com/yellowworldtotmu/debian-browser-vm/main/yunohost}"
SHIM_URL="${YNH_SHIM_URL:-https://raw.githubusercontent.com/yellowworldtotmu/yunohost-render/main/systemctl-shim.py}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET=/opt/ynh-shim
FILES="systemctl-stub.sh install-yunohost.sh start-yunohost.sh start-ynh-autostart.sh yunohost-shim.desktop"

mkdir -p "$TARGET" /tmp/debian-vm
if [ "$HERE" != "$TARGET" ] \
    || [ ! -f "$HERE/install-yunohost.sh" ] \
    || [ ! -f "$HERE/start-yunohost.sh" ] \
    || [ ! -f "$HERE/systemctl-shim.py" ] \
    || [ ! -f "$HERE/systemctl-stub.sh" ]; then
    echo "[ynh-bootstrap] downloading helper files"
    for f in $FILES; do
        curl -fsSL --retry 3 "$BASE_URL/$f" -o "$TARGET/$f" \
            || { echo "[ynh-bootstrap] download failed: $f"; exit 1; }
    done
    curl -fsSL --retry 3 "$SHIM_URL" -o "$TARGET/systemctl-shim.py" \
        || { echo "[ynh-bootstrap] download failed: systemctl-shim.py"; exit 1; }
    HERE="$TARGET"
fi

chmod 755 "$HERE"/*.sh "$HERE"/systemctl-shim.py 2>/dev/null || true
chmod 644 "$HERE/yunohost-shim.desktop" 2>/dev/null || true
if [ -f "$HERE/start-ynh-autostart.sh" ]; then
    install -m 755 "$HERE/start-ynh-autostart.sh" "$TARGET/start-ynh-autostart.sh"
fi
if [ -f "$HERE/yunohost-shim.desktop" ]; then
    install -m 644 "$HERE/yunohost-shim.desktop" /etc/xdg/autostart/yunohost-shim.desktop
fi

if [ ! -x /usr/bin/yunohost ] && [ ! -x /usr/local/bin/yunohost ]; then
    echo "[ynh-bootstrap] installing YunoHost at $(date -u +%FT%TZ)"
    bash "$HERE/install-yunohost.sh" || { echo "[ynh-bootstrap] YunoHost install failed"; exit 1; }
    echo "[ynh-bootstrap] YunoHost installed at $(date -u +%FT%TZ)"
else
    echo "[ynh-bootstrap] YunoHost package already present"
fi

echo "[ynh-bootstrap] starting YunoHost services at $(date -u +%FT%TZ)"
exec bash "$HERE/start-yunohost.sh"
