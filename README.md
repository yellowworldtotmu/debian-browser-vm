# Debian 12 Browser VM

A browser-accessible Debian 12 ("Bookworm") XFCE desktop, built from the
official [`debian:bookworm`](https://hub.docker.com/_/debian) Docker image and
served with TigerVNC + noVNC. Debian 12 is the release supported by YunoHost
stable.

## What is inside

- Official `debian:bookworm` base image
- XFCE desktop, terminal, Thunar file manager, mousepad, and Firefox ESR
- TigerVNC virtual display (`:1`, 1366×768 by default)
- noVNC web client served by websockify on Render's `$PORT` (default `10000`)
- YunoHost 12 helper scripts that install and start YunoHost without systemd
- A Debian desktop note with the YunoHost URL, login and limits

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

YunoHost 12 runs inside the desktop without systemd using the `systemctl`
shim in `yunohost/`. On the first desktop boot, the XFCE autostart entry
runs the official YunoHost installer and the post-install step. The install
can take several minutes; its log is `/tmp/debian-vm/yunohost.log`.

Inside the VM, open <https://yunohost.local/> in Firefox ESR. Accept the
self-signed certificate warning on the first visit.

- Admin page: <https://yunohost.local/yunohost/admin/>
- User: `ynhadmin`
- Password: `Ynh!Sandbox2026`

The shim starts NGINX, LDAP (`slapd` and `nslcd`), the YunoHost API and the
SSO portal. Mail, DNS, firewall and other systemd services do not run in
this container, so the sandbox is not a full public YunoHost server. Status
is written to `/tmp/debian-vm/yunohost-status.txt`.

On a real Debian 12 server with systemd, the install command is:

```bash
sudo apt update && sudo apt install -y curl
curl https://install.yunohost.org | sudo bash
```
