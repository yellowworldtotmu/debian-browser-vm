#!/bin/bash
# Apply the Debian VM wallpaper to the monitor XFCE actually created.
set -u

WP="/usr/share/backgrounds/debian-vm.svg"

apply_monitor() {
    local monitor="$1"
    xfconf-query -c xfce4-desktop \
        -p "/backdrop/screen0/${monitor}/workspace0/last-image" \
        -n -t string -s "$WP" 2>/dev/null || true
    xfconf-query -c xfce4-desktop \
        -p "/backdrop/screen0/${monitor}/workspace0/image-style" \
        -n -t int -s 5 2>/dev/null || true
    xfconf-query -c xfce4-desktop \
        -p "/backdrop/screen0/${monitor}/workspace0/image-show" \
        -n -t bool -s true 2>/dev/null || true
}

# Give xfdesktop a moment to create its Xfconf properties.
for _ in $(seq 1 40); do
    if xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -q '/last-image$'; then
        break
    fi
    sleep 0.25
done

# Update every wallpaper property that already exists for this session.
while IFS= read -r prop; do
    [ -n "$prop" ] || continue
    xfconf-query -c xfce4-desktop -p "$prop" -s "$WP" 2>/dev/null || true
done < <(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E '/last-image$' || true)

while IFS= read -r prop; do
    [ -n "$prop" ] || continue
    xfconf-query -c xfce4-desktop -p "$prop" -s 5 2>/dev/null || true
done < <(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep -E '/image-style$' || true)

# Also cover the names Xvnc/Xorg monitors commonly use.
apply_monitor "monitor0"
apply_monitor "monitorVNC-0"
apply_monitor "monitorscreen"
for output in $(xrandr --query 2>/dev/null | awk '/ connected/{print $1}'); do
    apply_monitor "monitor${output}"
done
