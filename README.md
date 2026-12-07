# insync-container

Run [Insync 3 Headless](https://www.insynchq.com/headless-for-linux) (sync client
for Google Drive, OneDrive, and Dropbox) in a container: secure, reproducible,
and easy to maintain. Built exclusively for **Linux (`linux/amd64`)** hosts and
Linux-based NAS platforms, with first-class support for
**[ZimaOS](https://www.zimaspace.com/zimaos)**, CasaOS, and other Linux NAS
environments (Synology, TrueNAS SCALE, Unraid, OpenMediaVault).
**macOS is not supported.**

This is a modern, from-scratch rewrite inspired by the now-unmaintained
[`tiredofit/docker-insync`](https://github.com/tiredofit/docker-insync) and
[`oneguynick/insync`](https://github.com/oneguynick/insync) projects. It uses
the official Insync 3 Headless APT repository (`apt.insync.io`), runs as a
non-root user, and keeps all logic in a small, auditable set of shell scripts.

## Features

- **Insync 3 Headless** installed from the official `apt.insync.io` repo (keyring
  with `signed-by`, not the deprecated `apt-key`).
- **Multi-cloud support** for Google Drive (`gd`), OneDrive (`od`), and Dropbox
  (`dx`) with multiple accounts.
- **Non-root** runtime user with configurable `PUID`/`PGID` so synced files are
  owned by your Linux/NAS user.
- **Interactive OAuth2 PKCE linking** via `make authorize` (idempotent when
  account slots are declared via `INSYNC<N>_*`).
- **`tini` as PID1** for correct signal handling and process reaping. No s6,
  no third-party base image.
- **Healthcheck** based on `insync-headless status`.
- **ZimaOS/CasaOS app-store metadata** baked into `docker-compose.yml`.

## Prerequisites

- A **Linux** host (`x86_64` / `amd64`) running Docker Engine (or a Linux-based
  NAS platform). Official Insync Headless builds support 64-bit x86 Linux only;
  macOS is not supported.
- An **Insync Headless / Server subscription** (assign your container's Machine
  ID from `make subscription` at <https://www.insynchq.com/dashboard>).

## Quick start (Docker Compose)

```bash
cp .env.example .env
# Edit .env: adjust PUID/PGID/TZ/DATA_DIR (and optional INSYNC1_* hints)
docker compose up -d
docker compose logs -f

# Link your cloud account interactively (OAuth2 PKCE)
make authorize
# Or specify cloud and target folder directly:
docker exec -it insync insync-authorize -c gd -p /data/gdrive -e LINK
```

Insync 3 Headless prints an OAuth2 login URL and prompts for the authorization
code returned in your browser. Once linked, Insync's persistent state lives in
`./data/.config/Insync-headless` and synced files land in `./data/<folder>/`.
Keep the `/data` volume and you will not need to re-authorize on container
restarts.

### Or with `docker run`

```bash
docker run -d --name insync --restart unless-stopped \
  -e PUID=1000 -e PGID=1000 -e TZ=America/Sao_Paulo \
  -v /your/nas/path:/data \
  ghcr.io/atmosmaciel/insync-container:latest

# Then link Google Drive (gd), OneDrive (od), or Dropbox (dx):
docker exec -it insync insync-authorize -c gd -p /data/gdrive
```

## Installing on ZimaOS

ZimaOS can run any Compose app:

1. In the ZimaOS dashboard open the **App Store -> Install a customized app**
   (the `+` / custom-install option).
2. Paste the contents of [`docker-compose.yml`](docker-compose.yml).
3. Adjust `PUID`/`PGID`/`TZ` and map `/data` to persistent NAS storage
   (e.g. `/DATA/AppData/insync`).
4. Deploy. Thanks to the `x-casaos` block, the app shows up with its icon and
   field descriptions.
5. Open a terminal into the container (`docker exec -it insync insync-authorize`)
   to complete the interactive OAuth2 PKCE login and link your account(s).
6. Run `docker exec insync gosu insync insync-headless subscription show` to get
   the Machine ID and assign your Insync Server subscription if required.

> **Note:** Zima hardware is x86 (`amd64`), which matches the published
> `linux/amd64` image and official Insync Headless Linux packages.

## Configuration

| Variable             | Required | Default         | Description                                                                    |
|----------------------|----------|-----------------|--------------------------------------------------------------------------------|
| `PUID`               | no       | `1000`          | User ID that owns synced files (match your Linux/NAS user).                    |
| `PGID`               | no       | `1000`          | Group ID that owns synced files.                                               |
| `TZ`                 | no       | `Etc/UTC`       | Timezone, e.g. `America/Sao_Paulo`.                                            |
| `INSYNC_CLOUD`       | no       | `gd`            | Default cloud provider: `gd` (Google Drive) \| `od` (OneDrive) \| `dx` (Dropbox). |
| `DOWNLOAD`           | no       | `LINK`          | Google Docs export (`gd` only): `LINK` \| `MS_OFFICE` \| `OPEN_DOCUMENT`.      |
| `INSYNC<N>_USERNAME` | no       | (none)          | Optional account email hint for idempotent `make authorize` (1..N contiguous). |
| `INSYNC<N>_CLOUD`    | no       | `gd`            | Cloud provider for account `#N`: `gd` \| `od` \| `dx`.                         |
| `INSYNC<N>_PATH`     | no       | `/data/<email>` | Local sync path inside `/data` for account `#N`.                               |
| `INSYNC<N>_DOWNLOAD` | no       | `LINK`          | Google Docs export option for account `#N` (`gd` only).                        |
| `PROXY_MODE`         | no       | `NONE`          | `NONE` \| `SYSTEM` \| `HTTP` \| `HTTPS` \| `SOCKS4` \| `SOCKS5`.               |
| `PROXY_HOST`/`PORT`  | if proxy | (none)          | Proxy host and port (used for `HTTP`/`HTTPS`/`SOCKS4`/`SOCKS5`).               |
| `PROXY_USER`/`PASS`  | no       | (none)          | Optional proxy credentials.                                                    |

When using numbered account slots (`INSYNC1_*`, `INSYNC2_*`, ...), keep them
**contiguous** starting at `1` (the authorizer stops at the first missing
`INSYNC<N>_USERNAME`).

## Maintenance

A `Makefile` wraps the common operations (`make help` lists them all). All
operational targets verify that the host OS is Linux (`check-linux`):

| Command              | What it does                                                        |
|----------------------|---------------------------------------------------------------------|
| `make check-linux`   | Verify the host OS is Linux.                                        |
| `make build`         | Build the image locally (`linux/amd64`).                            |
| `make up` / `down`   | Start / stop the Compose stack.                                     |
| `make logs`          | Follow logs.                                                        |
| `make status`        | Show Insync sync status (`insync-headless status`).                 |
| `make accounts`      | List linked cloud accounts (`insync-headless account list`).        |
| `make subscription`  | Show subscription status and Machine ID.                            |
| `make authorize`     | Interactively link accounts (`ARGS="-c gd|od|dx -p /data/..."`).    |
| `make shell`         | Root shell in the container.                                        |
| `make manage-sync`   | Selective-sync TUI (`ARGS="-a email -c gd"`).                       |
| `make manage-ignore` | Ignore rules CLI (`ARGS="-a email -c gd list"`).                    |
| `make lint`          | hadolint + shellcheck (if installed).                               |

### Selective sync / ignore rules

```bash
# Selective sync ncurses TUI:
make manage-sync ARGS="-a user@gmail.com -c gd"
# or: docker exec -it insync manage-sync -a user@gmail.com -c gd

# Ignore rules CLI (list / add / clear):
make manage-ignore ARGS="-a user@gmail.com -c gd list"
make manage-ignore ARGS="-a user@gmail.com -c gd add '*.tmp' node_modules"
```

## Troubleshooting

- **"requires an interactive terminal" during authorization:** Insync 3 Headless
  uses OAuth2 PKCE, which requires an interactive TTY (`docker exec -it`). Run
  `make authorize` or `docker exec -it insync insync-authorize -c gd`.
- **Subscription / Machine ID:** run `make subscription` to inspect the Machine
  ID and assign it to your subscription at <https://www.insynchq.com/dashboard>,
  then run `docker exec insync gosu insync insync-headless subscription refresh`.
- **Permission errors on synced files:** set `PUID`/`PGID` to your Linux/NAS
  user and recreate; the entrypoint re-owns `/data` when they change.
- **Moving to Debian trixie:** rebuild with
  `docker build --platform linux/amd64 --build-arg INSYNC_CODENAME=trixie .`
  and the matching base tag.

## How it works

`tini` is PID1 and runs `entrypoint.sh`, which: applies `PUID`/`PGID` and fixes
`/data` ownership -> starts a temporary daemon (waiting via `status` polling,
not a fixed sleep) -> configures the proxy via `set-proxy` -> reports linked
account status via `account list` -> stops the temporary daemon -> runs optional
`/custom-scripts/*.sh` hooks -> `exec`s the foreground daemon
(`insync-headless start --no-daemon`) as the runtime user.
See [`rootfs/usr/local/bin/`](rootfs/usr/local/bin/).

## Documentation

Full guides for deploying on new servers/NAS devices and daily operations live
in [`docs/`](docs/):

- [Server & NAS Installation Guide](docs/installation.md): deploy from GHCR
  releases, link accounts via OAuth2 PKCE, assign Machine ID, upgrade, and
  migrate.
- [Daily Usage & Operations Guide](docs/usage.md): status, multi-cloud account
  management, selective sync, ignore rules, proxies, custom hooks, and
  troubleshooting.

## Contributing

Build instructions, the local dev workflow, and the test checklist live in
[CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT (see [LICENSE](LICENSE)). Insync itself is proprietary and requires a
license; this project only packages the official `insync-headless` client.
