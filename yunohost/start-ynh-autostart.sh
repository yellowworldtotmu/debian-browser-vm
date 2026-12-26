#!/bin/bash
# XFCE autostart hook: install YunoHost on first boot, then keep it running.
LOG_DIR=/tmp/debian-vm
mkdir -p "$LOG_DIR"

if pgrep -f '/opt/ynh-shim/(bootstrap|start)-yunohost[.]sh' >/dev/null 2>&1; then
    exit 0
fi

if [ -x /opt/ynh-shim/bootstrap-yunohost.sh ]; then
    setsid /opt/ynh-shim/bootstrap-yunohost.sh >>"$LOG_DIR/yunohost.log" 2>&1 </dev/null &
fi
exit 0
