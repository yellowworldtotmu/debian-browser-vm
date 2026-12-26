# Debian 12 Browser VM

A browser-accessible Debian 12 ("Bookworm") XFCE desktop, built from the
official [`debian:bookworm`](https://hub.docker.com/_/debian) Docker image and
served with TigerVNC + noVNC. Debian 12 is the release supported by YunoHost
stable.

## What is inside

- Official `debian:bookworm` base image
- XFCE desktop, terminal, Thunar file manager, mousepad, and Firefox ESR
- TigerVNC virtual display (`:1`, 1366x768 by default)
- noVNC web client served by websockify on Render's `$PORT` (default `10000`)
- A Debian desktop note explaining how YunoHost is installed on a full
  Debian 12 server

## Deploy on Render

The repo includes [`render.yaml`](render.yaml). Create a **Web Service** from
this repo with:

- Runtime: **Docker**
- Plan: **Free**
- Region: **Frankfurt**
- Health check path: `/vnc.html`

The root page redirects to the desktop and connects automatically. On the
free plan the service sleeps after 15 minutes without traffic, takes about a
minute to wake, and uses an ephemeral filesystem. The container is public and
has no login screen, so do not store private data in it.

## Run locally

```bash
docker build -t debian-browser-vm .
docker run --rm -p 10000:10000 -e PORT=10000 debian-browser-vm
```

Open <http://localhost:10000>.

## YunoHost

YunoHost itself needs systemd as PID 1, root access, a public server, and a
domain name. This container is an unprivileged Render web service, so it
provides the supported Debian 12 base but does not run the YunoHost services.
On a real Debian 12 server, the install command is:

```bash
sudo apt update && sudo apt install -y curl
curl https://install.yunohost.org | sudo bash
```
