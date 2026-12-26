# Debian 12 Browser VM

A browser-accessible Debian 12 ("Bookworm") XFCE desktop, built from the
official [`debian:bookworm`](https://hub.docker.com/_/debian) Docker image and
served with TigerVNC + noVNC. Debian 12 is the release supported by YunoHost
stable.

## What is inside

- Official `debian:bookworm` base image
- XFCE desktop, terminal, Thunar file manager, mousepad, and Firefox ESR
- TigerVNC virtual display (`:1`, 1366×768 by default)
- noVNC web client served by websockify on port `10000`
- A Debian desktop note explaining how YunoHost is installed on a full
  Debian 12 server

## Run in GitHub Codespaces

Open the repository on GitHub and choose **Code > Codespaces > Create
codespace on main**. The dev container is built from the same `Dockerfile`.

The container starts the XFCE desktop on port `10000` and a Cloudflare quick
tunnel (`ENABLE_TUNNEL=1`). `.devcontainer/publish-url.sh` writes the public
`https://*.trycloudflare.com` URL to `public-url.txt` and a startup report to
`codespace-status.txt`.

The root page of the tunnel redirects to the desktop and connects
automatically. The tunnel URL changes when the Codespace restarts. Free
Codespaces stop after their idle timeout. The container is public and has no
login screen, so do not store private data in it.

The repo also includes [`render.yaml`](render.yaml) for Render, but Render
requires billing information to create new services.

## Run locally

```bash
docker build -t debian-browser-vm .
docker run --rm -p 10000:10000 -e PORT=10000 debian-browser-vm
```

Open <http://localhost:10000>.

## YunoHost

YunoHost itself needs systemd as PID 1, root access, a public server, and a
domain name. This container is an unprivileged cloud dev container, so it
provides the supported Debian 12 base but does not run the YunoHost services.
On a real Debian 12 server, the install command is:

```bash
sudo apt-get update && sudo apt-get install -y curl
curl https://install.yunohost.org | sudo bash
```
