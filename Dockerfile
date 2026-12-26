# syntax=docker/dockerfile:1

# Debian 12 "Bookworm" is the current stable base supported by YunoHost.
FROM debian:bookworm

LABEL org.opencontainers.image.title="Debian 12 Browser VM" \
      org.opencontainers.image.description="Debian 12 Bookworm XFCE desktop served in a browser with noVNC" \
      org.opencontainers.image.base.name="docker.io/library/debian:bookworm"

ARG DEBIAN_FRONTEND=noninteractive

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    HOME=/root \
    USER=root \
    DISPLAY=:1 \
    XDG_RUNTIME_DIR=/tmp/runtime-root \
    LIBGL_ALWAYS_SOFTWARE=1 \
    MOZ_DISABLE_CONTENT_SANDBOX=1 \
    MOZ_DISABLE_GMP_SANDBOX=1

# Desktop, VNC server, WebSocket bridge, and a few daily tools.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        wget \
        git \
        less \
        nano \
        psmisc \
        procps \
        sudo \
        xz-utils \
        dbus-x11 \
        xfce4 \
        xfce4-terminal \
        mousepad \
        desktop-base \
        adwaita-icon-theme \
        tango-icon-theme \
        fonts-dejavu-core \
        fonts-liberation \
        tigervnc-standalone-server \
        novnc \
        websockify \
        x11-xserver-utils \
        xauth \
        firefox-esr \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Cloudflare quick tunnel client, used by the Codespaces launch hook.
RUN curl -fsSL -o /usr/local/bin/cloudflared \
        https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 \
    && chmod 755 /usr/local/bin/cloudflared \
    && /usr/local/bin/cloudflared --version

# Desktops need some directories and preseeded XFCE settings.
RUN mkdir -p /root/Desktop \
        /root/.config/xfce4/xfconf/xfce-perchannel-xml \
        /usr/share/backgrounds \
        /etc/xdg/autostart \
    && cp /etc/xdg/xfce4/panel/default.xml \
        /root/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml

COPY assets/wallpaper.svg /usr/share/backgrounds/debian-vm.svg
COPY config/xfce4-desktop.xml /root/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml
COPY config/xfce4-session.xml /root/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml
COPY web/index.html /usr/share/novnc/index.html
COPY root/YunoHost-Notes.txt /root/Desktop/YunoHost-Notes.txt
COPY set-wallpaper.sh /usr/local/bin/set-wallpaper
COPY autostart/debian-vm-wallpaper.desktop /etc/xdg/autostart/debian-vm-wallpaper.desktop
COPY entrypoint.sh /usr/local/bin/start-desktop

# YunoHost 12 helper scripts. The container has no systemd, so the official
# installer and the post-install step run on first boot through the shim.
COPY yunohost/ /opt/ynh-shim/
COPY yunohost/yunohost-shim.desktop /etc/xdg/autostart/yunohost-shim.desktop

RUN chmod 755 /usr/local/bin/start-desktop /usr/local/bin/set-wallpaper \
    && chmod 755 /opt/ynh-shim/*.sh \
    && if [ -f /opt/ynh-shim/systemctl-shim.py ]; then chmod 755 /opt/ynh-shim/systemctl-shim.py; fi \
    && chmod 644 /root/Desktop/YunoHost-Notes.txt \
        /etc/xdg/autostart/debian-vm-wallpaper.desktop \
        /etc/xdg/autostart/yunohost-shim.desktop \
        /opt/ynh-shim/yunohost-shim.desktop \
        /root/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml \
        /root/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml

EXPOSE 10000

CMD ["/usr/local/bin/start-desktop"]
