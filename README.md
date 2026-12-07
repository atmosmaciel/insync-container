# insync-container

Run [Insync](https://www.insynchq.com/) (the Google Drive sync client) in a
container: secure, reproducible, and easy to maintain. Built exclusively for **Linux (`linux/amd64`)** hosts and
Linux-based NAS platforms, with first-class
support for **[ZimaOS](https://www.zimaspace.com/zimaos)**, CasaOS, and other
Linux NAS environments (Synology, TrueNAS SCALE, Unraid, OpenMediaVault). **macOS is not supported.**

This is a modern, from-scratch rewrite inspired by the now-unmaintained
[`tiredofit/docker-insync`](https://github.com/tiredofit/docker-insync) and
[`oneguynick/insync`](https://github.com/oneguynick/insync) projects. It uses
the current Insync APT repository, runs as a non-root user, and keeps all logic
in a small, auditable set of shell scripts.

## Features

- **Current Insync** installed from the official `apt.insync.io` repo (keyring
  with `signed-by`, not the deprecated `apt-key`).
- **Non-root** runtime user with configurable `PUID`/`PGID` — synced files are
  owned by your NAS user.
- **Multiple accounts** via numbered env vars (`INSYNC1_*`, `INSYNC2_*`, …).
- **Idempotent authorization** — an already-linked account is never re-linked,
  so restarts are safe.
- **`tini` as PID1** for correct signal handling and process reaping. No s6,
  no third-party base image.
- **Healthcheck** based on the Insync daemon status.
- **ZimaOS/CasaOS app-store metadata** baked into `docker-compose.yml`.

## Prerequisites

- A **Linux** host (`x86_64` / `amd64`) running Docker Engine (or a Linux-based
  NAS platform). macOS is not supported.
- A **paid Insync license** linked to your Google account.
- An **auth code** from <https://www.insynchq.com/auth>. It expires quickly:
  generate it right before the first start.

## Quick start (Docker Compose)

```bash
cp .env.example .env
# Edit .env: set INSYNC1_USERNAME and a fresh INSYNC1_AUTH_CODE
docker compose up -d
docker compose logs -f
```

Synced files land in `./data/<your-email>/`; Insync's own state lives in
`./data/.config/Insync`. Keep that volume and you never need to re-authorize.

### Or with `docker run`

```bash
docker run -d --name insync --restart unless-stopped \
  -e PUID=1000 -e PGID=1000 -e TZ=America/Sao_Paulo \
  -e INSYNC1_USERNAME=user@gmail.com \
  -e INSYNC1_AUTH_CODE=PASTE_FRESH_CODE \
  -e INSYNC1_DOWNLOAD=link \
  -v /your/nas/path:/data \
  ghcr.io/atmosmaciel/insync-docker:latest
```

## Installing on ZimaOS

ZimaOS can run any Compose app:

1. In the ZimaOS dashboard open the **App Store → Install a customized app**
   (the `+` / custom-install option).
2. Paste the contents of [`docker-compose.yml`](docker-compose.yml).
3. Set the environment values for your account (`INSYNC1_USERNAME`,
   `INSYNC1_AUTH_CODE`) and adjust `PUID`/`PGID`/`TZ` and the `/data` volume to
   point at your NAS storage (e.g. `/DATA/AppData/insync`).
4. Deploy. Thanks to the `x-casaos` block, the app shows up with its icon and
   field descriptions.

> **Note:** Zima hardware is x86 (`amd64`), which is what the published image
> targets.

## Configuration

| Variable            | Required  | Default   | Description                                                       |
|---------------------|-----------|-----------|-------------------------------------------------------------------|
| `PUID`              | no        | `1000`    | User ID that owns synced files (match your NAS user).             |
| `PGID`              | no        | `1000`    | Group ID that owns synced files.                                  |
| `TZ`                | no        | `Etc/UTC` | Timezone, e.g. `America/Sao_Paulo`.                               |
| `INSYNC1_USERNAME`  | **yes**   | —         | Primary Google Drive account email.                               |
| `INSYNC1_AUTH_CODE` | first run | —         | One-time code from the auth URL. Optional once the account links. |
| `INSYNC1_DOWNLOAD`  | no        | `link`    | Doc export: `link` (.gdoc) \| `ms-office` \| `open-document`.     |
| `INSYNC<N>_*`       | no        | —         | Additional accounts, numbered contiguously from 1.                |
| `PROXY_MODE`        | no        | `NONE`    | `NONE` \| `HTTP` \| `SOCKS4` \| `SOCKS5`.                         |
| `PROXY_HOST`/`PORT` | if proxy  | —         | Proxy host and port.                                              |
| `PROXY_USER`/`PASS` | no        | —         | Proxy credentials.                                                |

Multiple accounts must be **contiguous** starting at `1` (the authorizer stops
at the first missing `INSYNC<N>_USERNAME`). When adding `INSYNC2_*` etc. via
Compose, also declare them in the `environment:` block of `docker-compose.yml`.

## Maintenance

A `Makefile` wraps the common operations (`make help` lists them all). All
operational targets verify that the host OS is Linux (`check-linux`):

| Command              | What it does                                            |
|----------------------|---------------------------------------------------------|
| `make check-linux`   | Verify the host OS is Linux.                            |
| `make build`         | Build the image locally (`linux/amd64`).                |
| `make up` / `down`   | Start / stop the Compose stack.                         |
| `make logs`          | Follow logs.                                            |
| `make status`        | Show Insync sync status (`get_status`).                 |
| `make authorize`     | Re-run idempotent account authorization (live).         |
| `make shell`         | Root shell in the container.                            |
| `make manage-sync`   | Selective-sync TUI (`ARGS=email` to target an account). |
| `make manage-ignore` | Ignore-list TUI.                                        |
| `make lint`          | hadolint + shellcheck (if installed).                   |

### Selective sync / ignore lists

```bash
make manage-sync     # or: docker exec -it insync manage-sync
make manage-ignore   # or: docker exec -it insync manage-ignore
```

## Troubleshooting

- **Account not linking / "auth code expired":** auth codes are single-use and
  short-lived. Generate a fresh one at <https://www.insynchq.com/auth>, update
  `INSYNC<N>_AUTH_CODE`, then `make authorize` (or recreate the container).
- **Permission errors on synced files:** set `PUID`/`PGID` to your NAS user and
  recreate; the entrypoint re-owns `/data` when they change.
- **Moving to Debian trixie:** rebuild with
  `docker build --build-arg INSYNC_CODENAME=trixie .` and the matching base tag.

## How it works

`tini` is PID1 and runs `entrypoint.sh`, which: applies `PUID`/`PGID` and fixes
`/data` ownership → validates config → sets the proxy → starts a temporary
daemon (waiting via status polling, not a fixed sleep) → authorizes accounts
idempotently → enables autostart → stops the temporary daemon → `exec`s the
foreground daemon (`insync-headless start --no-daemon`) as the runtime user.
See [`rootfs/usr/local/bin/`](rootfs/usr/local/bin/).

## Contributing

Build instructions, the local dev workflow, and the test checklist live in
[CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT — see [LICENSE](LICENSE). Insync itself is proprietary and requires a
license; this project only packages the official `insync-headless` client.
