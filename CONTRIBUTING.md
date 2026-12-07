# Contributing & Development

Thanks for your interest in improving **insync-container**. This guide covers how
to build, run, and test the project locally.

## Project layout

```
Dockerfile                       # image definition (debian-slim + insync-headless 3.x)
docker-compose.yml               # Linux/NAS compose (linux/amd64) + x-casaos metadata
Makefile                         # Linux-enforced dev/operator tasks (run `make help`)
AGENTS.md                        # guidance for AI coding agents
docs/                            # server/NAS installation and daily usage guides
rootfs/                          # files overlaid onto the image at /
  usr/local/bin/                 # entrypoint + helper scripts (the real logic)
    entrypoint.sh                #   PID1 lifecycle (via tini)
    lib-insync.sh                #   shared bash helpers (sourced)
    insync-authorize             #   interactive OAuth2 PKCE account linking
    manage-sync                  #   selective-sync ncurses TUI wrapper
    manage-ignore                #   ignore-rules CLI wrapper
    healthcheck.sh               #   container health probe (`insync-headless status`)
  etc/insync-container/defaults.env # internal defaults sourced by the scripts
.github/workflows/build.yml      # CI: lint + build (PR), publish to GHCR (main/tags/release)
.github/workflows/release-please.yml # automated release PRs, CHANGELOG.md, tags, and releases
release-please-config.json       # release-please configuration (Conventional Commits)
.release-please-manifest.json    # current released semver tracked by release-please
```

The path of a file under `rootfs/` **is** its path inside the image (the
Dockerfile does `COPY rootfs/ /`). Edit scripts there to change runtime behavior.

## Prerequisites

| Tool / Platform  | Required    | Purpose                                                       |
|------------------|-------------|---------------------------------------------------------------|
| Linux (`x86_64`) | yes         | Only Linux hosts are supported (macOS is not supported).      |
| Docker + Compose | yes         | Build and run the image (`linux/amd64`).                      |
| `make`           | recommended | Wraps every common task (validates Linux host via `uname -s`).|
| `shellcheck`     | for linting | Static analysis of the bash scripts.                          |
| `hadolint`       | for linting | Dockerfile linting.                                           |

Install the linters (optional, used by `make lint`):

```bash
# Debian/Ubuntu
sudo apt-get install -y shellcheck
# hadolint (binary release)
sudo curl -fsSL -o /usr/local/bin/hadolint \
  https://github.com/hadolint/hadolint/releases/latest/download/hadolint-Linux-x86_64
sudo chmod +x /usr/local/bin/hadolint
```

To test a cloud account end-to-end you also need an **Insync Headless / Server
subscription** (assign the container Machine ID from `make subscription` at
<https://www.insynchq.com/dashboard>).

## Build locally

All operational `Makefile` targets run `check-linux` first and build explicitly
for `PLATFORM=linux/amd64`:

```bash
make build                       # builds ghcr.io/atmosmaciel/insync-container:latest (linux/amd64)
# or override the image/tag:
make build IMAGE=insync-container TAG=dev
# or directly:
docker build --platform linux/amd64 -t insync-container:dev .
```

Build against a different Debian release (e.g. trixie):

```bash
docker build --platform linux/amd64 --build-arg INSYNC_CODENAME=trixie -t insync-container:trixie .
```

## Run locally

```bash
cp .env.example .env             # adjust PUID/PGID/TZ/DATA_DIR as needed
make up                          # docker compose up -d
make logs                        # follow startup
make status                      # insync-headless status
make authorize                   # interactive OAuth2 PKCE login (gd, od, or dx)
```

To run the image you just built (instead of pulling from GHCR), edit
`docker-compose.yml`: comment the `image:` line and uncomment `build: .`.

Useful loops while developing:

```bash
make restart                     # recreate the stack (verifies state persistence)
make accounts                    # list linked cloud accounts
make subscription                # show subscription status and Machine ID
make shell                       # root shell inside the container
make down                        # stop and remove
```

## Lint & validate

Run before opening a PR:

```bash
make lint                        # hadolint + shellcheck (skips gracefully if absent)
bash -n rootfs/usr/local/bin/*   # quick syntax check of all scripts
docker compose config            # validate compose configuration
```

## Manual test checklist

1. `make build` succeeds; `make lint` is clean.
2. `make up` starts cleanly -> logs show: `insync-headless` version, PUID/PGID
   setup, temporary daemon ready, proxy config, account check, foreground daemon
   takes over.
3. `docker inspect --format '{{.State.Health.Status}}' insync` -> `healthy`.
4. `make authorize` (or `make authorize ARGS="-c gd -p /data/gdrive"`) displays
   the OAuth2 PKCE URL, accepts the browser auth code, and links the account.
5. `make accounts` and `make status` report the linked account; files appear in
   `./data/<folder>/`.
6. `make restart` -> the account remains linked from persisted state in
   `./data/.config/Insync-headless` without re-authorization.
7. `make manage-sync` opens the selective-sync TUI and
   `make manage-ignore ARGS="list"` lists ignore rules.

## Coding conventions

- **Bash:** `#!/usr/bin/env bash`, `set -euo pipefail`, quote expansions, keep
  shared logic in `lib-insync.sh`. Scripts must pass `shellcheck -x`.
- **Never log secrets** (proxy passwords, auth codes). Use `require_var` to
  validate inputs without echoing them.
- **Run insync-headless as the unprivileged user** via `run_as_insync` (gosu);
  only privileged setup (usermod/chown) runs as root.
- **Keep changes idempotent:** the entrypoint runs on every container start.
- **Conventional Commits** for messages: `feat:`, `fix:`, `chore:`, `docs:`,
  `refactor:`, `test:`.

## Pull requests & releases

1. Branch from `main`.
2. Make the change using Conventional Commits (`feat:`, `fix:`, `chore:`, etc.);
   run the lint + manual test checklist above.
3. Open the PR: CI runs `lint` and validates the `linux/amd64` build.
4. On merge to `main`:
   - `build.yml` publishes `:latest` to GHCR.
   - `release-please.yml` opens or updates a Release PR that bumps
     `.release-please-manifest.json` and updates `CHANGELOG.md` automatically.
5. Merging the Release PR creates the `vX.Y.Z` tag and GitHub Release, and
   triggers `build.yml` via `workflow_call` to publish `:X.Y.Z`, `:X.Y`, and
   `:latest` to GHCR.
6. To rebuild `:latest` without a code change (for example, after a new
   `insync-headless` `.deb` release), trigger `build.yml` via `workflow_dispatch`.
