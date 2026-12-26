#!/bin/bash
# Install YunoHost 12 into this Debian 12 container.
# The container has no systemd, so a small systemctl stub is used during apt.
set -euo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DEBIAN_FRONTEND=noninteractive
export HOME=/root

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STUB="${YNH_STUB:-$HERE/systemctl-stub.sh}"

if [ -x /usr/bin/yunohost ] || [ -x /usr/local/bin/yunohost ]; then
    echo "[ynh-install] YunoHost is already installed"
    exit 0
fi

if [ ! -f "$STUB" ]; then
    echo "[ynh-install] missing stub: $STUB" >&2
    exit 1
fi

echo "[ynh-install] installing build-time systemctl stub"
dpkg-divert --local --add /usr/bin/systemctl >/dev/null 2>&1 || true
install -m 755 "$STUB" /usr/bin/systemctl
cp /usr/bin/systemctl /usr/local/bin/systemctl

# Keep resolvconf from replacing the container's DNS settings.
echo "resolvconf resolvconf/linkify-resolvconf boolean false" | debconf-set-selections

echo "[ynh-install] running official YunoHost installer (-a -f) at $(date -u +%FT%TZ)"
curl -fsSL --retry 3 https://install.yunohost.org -o /tmp/install-yunohost-official.sh
bash /tmp/install-yunohost-official.sh -a -f
rm -f /tmp/install-yunohost-official.sh
echo "[ynh-install] official installer finished at $(date -u +%FT%TZ)"
