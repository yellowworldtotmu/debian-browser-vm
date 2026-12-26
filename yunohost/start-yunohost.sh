#!/bin/bash
# Start YunoHost 12 in this Debian 12 container without systemd.
# Installed and started by bootstrap-yunohost.sh. Runs as root.
set -u

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export HOME=/root
export MALLOC_ARENA_MAX=2

# slapd preallocates its connection table from the open-file limit.
ulimit -n 4096 2>/dev/null || true

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR=/tmp/debian-vm
STATUS_FILE="$LOG_DIR/yunohost-status.txt"
POSTINSTALL_LOG="$LOG_DIR/yunohost-postinstall.log"
mkdir -p "$LOG_DIR" /run/slapd /run/php /run/nginx /var/log/ynh-render
chown openldap:openldap /run/slapd 2>/dev/null || true

DOMAIN_NAME="${YNH_DOMAIN:-yunohost.local}"
ADMIN_USER="${YNH_ADMIN_USER:-ynhadmin}"
ADMIN_FULLNAME="${YNH_ADMIN_FULLNAME:-YunoHost Admin}"
ADMIN_PASS="${YNH_ADMIN_PASS:-Ynh!Sandbox2026}"

log() { echo "[ynh] $(date -u +%FT%TZ) $*"; }

# 1. Use the runtime shim instead of the build-time stub.
SHIM="$HERE/systemctl-shim.py"
[ -f "$SHIM" ] || SHIM=/usr/local/bin/systemctl-runtime
install -m 755 "$SHIM" /usr/local/bin/systemctl-runtime
cp /usr/local/bin/systemctl-runtime /usr/local/bin/systemctl
cp /usr/local/bin/systemctl-runtime /usr/bin/systemctl
chmod +x /usr/local/bin/systemctl /usr/bin/systemctl

# 2. Make the YunoHost domain resolve to this machine inside the VM.
if ! grep -qE "^[^#]*[[:space:]]${DOMAIN_NAME}([[:space:]]|$)" /etc/hosts 2>/dev/null; then
    echo "127.0.0.1 ${DOMAIN_NAME}" >> /etc/hosts
fi

# 3. LDAP map size: the default 100 MB map is large for small containers.
for f in $(grep -rl 'olcDbMaxSize: 104857600' /etc/ldap/slapd.d 2>/dev/null || true); do
    sed -i 's/olcDbMaxSize: 104857600/olcDbMaxSize: 20971520/' "$f"
done

# 4. slapd (LDAP) and nslcd must run before postinstall.
log "starting slapd and nslcd"
systemctl start slapd
sleep 2
systemctl start nslcd

# 5. Skip the postinstall app-logo downloads (one slow request per logo).
CATALOG_PY=$(python3 -c 'import yunohost.app_catalog, inspect; print(inspect.getsourcefile(yunohost.app_catalog))' 2>/dev/null || true)
if [ -n "${CATALOG_PY:-}" ] && [ -f "$CATALOG_PY" ]; then
    python3 - "$CATALOG_PY" <<'PY'
import sys
path = sys.argv[1]
src = open(path).read()
needle = "        if len(logos_to_download) > 20:"
if needle in src and "skip logo downloads" not in src:
    src = src.replace(needle, "        continue  # skip logo downloads\n" + needle, 1)
    open(path, "w").write(src)
PY
    log "app catalog logo download patch applied"
fi

# 6. First boot: run the YunoHost post-install (domain, admin user, certs).
if [ ! -f /etc/yunohost/installed ]; then
    log "running YunoHost postinstall for $DOMAIN_NAME (this can take several minutes)"
    timeout -k 15 1200 yunohost tools postinstall \
        -d "$DOMAIN_NAME" \
        -u "$ADMIN_USER" \
        -F "$ADMIN_FULLNAME" \
        -p "$ADMIN_PASS" \
        --ignore-dyndns --force-diskspace </dev/null >"$POSTINSTALL_LOG" 2>&1
    POSTINSTALL_RC=$?
    log "postinstall rc=$POSTINSTALL_RC"
    tail -n 40 "$POSTINSTALL_LOG" || true
else
    POSTINSTALL_RC=0
    log "postinstall already done"
fi

# 7. YunoHost asks systemd over D-Bus for service status. This container has
#    no systemd D-Bus, so add a fallback to the systemctl shim.
SERVICE_PY=$(python3 -c 'import yunohost.service, inspect; print(inspect.getsourcefile(yunohost.service))' 2>/dev/null || true)
if [ -n "${SERVICE_PY:-}" ] && [ -f "$SERVICE_PY" ]; then
    python3 - "$SERVICE_PY" <<'PY'
import sys
path = sys.argv[1]
src = open(path).read()
if "render_service_status_fallback" not in src:
    src += '''

# render_service_status_fallback: no systemd DBus in this container.
_render_real_get_service_information_from_systemd = _get_service_information_from_systemd

def _get_service_information_from_systemd(service):
    try:
        return _render_real_get_service_information_from_systemd(service)
    except Exception:
        import subprocess as _render_sp
        name = service[:-8] if service.endswith(".service") else service
        try:
            active = _render_sp.run(
                ["systemctl", "is-active", name],
                stdout=_render_sp.DEVNULL, stderr=_render_sp.DEVNULL,
            ).returncode == 0
        except Exception:
            active = False
        return (
            {
                "LoadState": "loaded",
                "SubState": "running" if active else "dead",
                "UnitFileState": "enabled",
                "Description": name,
                "StateChangeTimestamp": 0,
            },
            {},
        )
'''
    open(path, "w").write(src)
PY
    log "service status fallback patch applied"
fi

# 8. Start the YunoHost services through the shim.
start_core_services() {
    for service in slapd nslcd nginx yunohost-api yunohost-portal-api; do
        systemctl start "$service" || log "start $service failed"
    done
}
start_core_services

write_status() {
    local admin_code portal_code
    admin_code=$(curl -sk -m 10 -H "Host: $DOMAIN_NAME" -o /dev/null -w '%{http_code}' "https://127.0.0.1/yunohost/admin/" 2>/dev/null || true)
    portal_code=$(curl -sk -m 10 -H "Host: $DOMAIN_NAME" -o /dev/null -w '%{http_code}' "https://127.0.0.1/" 2>/dev/null || true)
    {
        echo "updated_at=$(date -u +%FT%TZ)"
        echo "domain=$DOMAIN_NAME"
        echo "admin_user=$ADMIN_USER"
        echo "installed=$([ -f /etc/yunohost/installed ] && echo yes || echo no)"
        echo "postinstall_rc=$POSTINSTALL_RC"
        echo "yunohost=$(yunohost --version 2>&1 | tr '\n' ' ')"
        echo "admin_http=$admin_code"
        echo "portal_http=$portal_code"
        echo "--- services"
        for service in slapd nslcd nginx yunohost-api yunohost-portal-api; do
            printf '%s: %s\n' "$service" "$(systemctl is-active "$service" 2>&1 || true)"
        done
        echo "--- postinstall log (tail)"
        tail -n 30 "$POSTINSTALL_LOG" 2>/dev/null || true
    } >"$STATUS_FILE" 2>&1
    chmod 644 "$STATUS_FILE" 2>/dev/null || true
}
write_status

# 9. Keep the core services running.
trap 'log "stopping"; exit 0' TERM INT
while true; do
    sleep 30
    for service in slapd nslcd nginx yunohost-api yunohost-portal-api; do
        systemctl start "$service" >/dev/null 2>&1 || true
    done
    write_status
done
