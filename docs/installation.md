# Server & NAS Installation Guide

This guide walks through deploying **insync-container** on a brand new **Linux
(`x86_64` / `amd64`)** server or Linux-based NAS platform using the pre-built
images published to GitHub Container Registry (GHCR). You do not need to clone
this repository or build the image on the target server.

> **Platform requirement:** Linux `x86_64` (`amd64`) only. Official Insync 3
> Headless packages target 64-bit x86 Linux exclusively; macOS and ARM hosts are
> not supported.

## Prerequisites

- A Linux `x86_64` (`amd64`) server or Linux-based NAS (ZimaOS, CasaOS,
  Synology, TrueNAS SCALE, Unraid, OpenMediaVault).
- Docker Engine and Docker Compose v2 (`docker compose`).
- An active **Insync Headless / Server** subscription (managed at
  <https://www.insynchq.com/dashboard>).
- If the GHCR package is private, authenticate Docker once with a GitHub token
  holding `read:packages`:

```bash
echo "$GHCR_TOKEN" | docker login ghcr.io -u atmosmaciel --password-stdin
```

## Choosing an Image Tag

Every release cut by `release-please` publishes multiple tags to
`ghcr.io/atmosmaciel/insync-container`:

| Tag example | Behavior | Best for |
|-------------|----------|----------|
| `:1.0.0`    | Immutable exact version. | Strict reproducibility in production. |
| `:1.0`      | Tracks patch updates (`1.0.x`) within minor `1.0`. | Servers and NAS devices (recommended). |
| `:latest`   | Tracks every merge to `main`, including unreleased commits. | Testing and development. |

## Step 1: Prepare Directories and Check `PUID` / `PGID`

Create a dedicated directory for the Compose file and persistent data, then find
the numeric user and group IDs (`uid`/`gid`) that should own synced files on the
host:

```bash
mkdir -p /srv/insync/data
cd /srv/insync
id
```

Note the `uid` and `gid` values (for example `1000` and `1000`).

## Step 2: Create `docker-compose.yml`

Create `/srv/insync/docker-compose.yml` and adjust `PUID`, `PGID`, `TZ`, and the
image tag (`:1.0` or `:1.0.0`):

```yaml
services:
  insync:
    image: ghcr.io/atmosmaciel/insync-container:1.0
    platform: linux/amd64
    container_name: insync
    restart: unless-stopped
    environment:
      PUID: 1000
      PGID: 1000
      TZ: America/Sao_Paulo
      # Default cloud provider: gd (Google Drive) | od (OneDrive) | dx (Dropbox)
      INSYNC_CLOUD: gd
      # Google Docs export option (gd only): LINK | MS_OFFICE | OPEN_DOCUMENT
      DOWNLOAD: LINK
      # Optional proxy settings:
      # PROXY_MODE: NONE # NONE | SYSTEM | HTTP | HTTPS | SOCKS4 | SOCKS5
      # PROXY_HOST: proxy.local
      # PROXY_PORT: 3128
      # PROXY_USER: ""
      # PROXY_PASS: ""
    volumes:
      - /srv/insync/data:/data
      # Optional root-owned *.sh hooks run before the foreground daemon starts:
      # - /srv/insync/custom-scripts:/custom-scripts:ro
    healthcheck:
      test: ["CMD", "/usr/local/bin/healthcheck.sh"]
      interval: 1m
      timeout: 10s
      start_period: 2m
      retries: 3
```

## Step 3: Start the Container and Verify Health

Start the service in the background and follow startup logs:

```bash
docker compose up -d
docker compose logs -f
```

Within a few seconds the entrypoint finishes setup and hands off to the
foreground daemon (`Handing off to foreground daemon: insync-headless start --no-daemon`).
Verify that the daemon responds to the health probe:

```bash
docker exec insync /usr/local/bin/healthcheck.sh
```

Before any account is linked, this prints `No accounts added yet...` and exits
with code `0`.

## Step 4: Link Cloud Accounts (Interactive OAuth2 PKCE)

Insync 3 Headless uses interactive **OAuth2 with PKCE**: each invocation
generates a per-session authorization URL and reads the resulting code from
stdin. Always run `insync-authorize` with an interactive TTY (`docker exec -it`):

```bash
# Link a Google Drive account:
docker exec -it insync insync-authorize -c gd -p /data/gdrive -e LINK

# Link a OneDrive account (optional):
docker exec -it insync insync-authorize -c od -p /data/onedrive

# Link a Dropbox account (optional):
docker exec -it insync insync-authorize -c dx -p /data/dropbox
```

Follow the prompts in your terminal:

1. Open the OAuth2 login URL printed by `insync-headless` in any browser.
2. Sign in and grant Insync access to your cloud account.
3. Copy the authorization code displayed by the browser.
4. Paste the code at the `Please enter the auth code:` prompt.

Account state and sync metadata are persisted in
`/srv/insync/data/.config/Insync-headless`. Keep this directory across restarts
and image upgrades so you never need to re-authorize.

## Step 5: Assign Your Subscription (Machine ID)

Retrieve the Machine ID assigned to this container:

```bash
docker exec insync gosu insync insync-headless subscription show
```

1. Open <https://www.insynchq.com/dashboard> and assign the displayed Machine ID
   to your Insync Headless / Server subscription.
2. Refresh the subscription state inside the container:

```bash
docker exec insync gosu insync insync-headless subscription refresh
docker exec insync gosu insync insync-headless subscription show
```

## Installing on ZimaOS / CasaOS

ZimaOS and CasaOS can import the Compose file directly:

1. Open **App Store -> Install a customized app**.
2. Paste [`docker-compose.yml`](../docker-compose.yml) (optionally replacing
   `:latest` with a release tag such as `:1.0`).
3. Set `PUID`, `PGID`, `TZ`, and map `/data` to persistent NAS storage (for
   example `/DATA/AppData/insync`).
4. Deploy the app.
5. Open a shell inside the `insync` container (via SSH or the web terminal) and
   complete Steps 4 and 5 above:

```bash
docker exec -it insync insync-authorize -c gd -p /data/gdrive -e LINK
docker exec insync gosu insync insync-headless subscription show
```

## Upgrading to a New Release

Because all state lives in `/data`, upgrading only requires pulling the new
image tag and recreating the container:

```bash
cd /srv/insync
# If pinned to an exact tag (e.g. :1.0.0), update the tag in docker-compose.yml first.
docker compose pull
docker compose up -d
docker compose logs -f
```

## Migrating to Another Server

1. Stop the container on the old server (`docker compose down`) so the SQLite
   state in `/data/.config/Insync-headless` is flushed cleanly.
2. Copy `/srv/insync/docker-compose.yml` and `/srv/insync/data` (preserving
   permissions, e.g. with `rsync -aHAX`) to the new Linux host.
3. Start the container on the new server (`docker compose up -d`).
4. Check `subscription show` and reassign the Machine ID at
   <https://www.insynchq.com/dashboard> if the container Machine ID changes.
