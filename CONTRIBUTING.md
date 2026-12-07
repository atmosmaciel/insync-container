# Contributing & Development

Thanks for your interest in improving **insync-docker**. This guide covers how
to build, run, and test the project locally.

## Project layout

```
Dockerfile                       # image definition (debian-slim + insync-headless)
docker-compose.yml               # Linux/NAS compose (linux/amd64) + x-casaos metadata
Makefile                         # Linux-enforced dev/operator tasks (run `make help`)
AGENTS.md                        # guidance for AI coding agents
rootfs/                          # files overlaid onto the image at /
  usr/local/bin/                 # entrypoint + helper scripts (the real logic)
    entrypoint.sh                #   PID1 lifecycle (via tini)
    lib-insync.sh                #   shared bash helpers (sourced)
    insync-authorize             #   idempotent account linking
    manage-sync / manage-ignore  #   selective-sync / ignore TUIs
    healthcheck.sh               #   container health probe
  etc/insync-docker/defaults.env # internal defaults sourced by the scripts
.github/workflows/build.yml      # CI: PR build + GHCR publish on main/tags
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

To test a Google Drive account end-to-end you also need a **paid Insync
license** and a fresh **auth code** from <https://www.insynchq.com/auth>.

## Build locally

All operational `Makefile` targets run `check-linux` first and build explicitly
for `PLATFORM=linux/amd64`:

```bash
make build                       # builds ghcr.io/atmosmaciel/insync-docker:latest (linux/amd64)
# or override the image/tag:
make build IMAGE=insync-docker TAG=dev
# or directly:
docker build --platform linux/amd64 -t insync-docker:dev .
```

Build against a different Debian release (e.g. trixie):

```bash
docker build --build-arg INSYNC_CODENAME=trixie -t insync-docker:trixie .
```

## Run locally

```bash
cp .env.example .env             # then edit: INSYNC1_USERNAME + fresh INSYNC1_AUTH_CODE
make up                          # docker compose up -d
make logs                        # follow startup
make status                      # get_status — confirm the account links
```

To run the image you just built (instead of pulling from GHCR), edit
`docker-compose.yml`: comment the `image:` line and uncomment `build: .`.

Useful loops while developing:

```bash
make restart                     # recreate the stack (verifies idempotent re-auth)
make shell                       # root shell inside the container
make authorize                   # re-run account authorization live
make down                        # stop and remove
```

## Lint & validate

Run before opening a PR:

```bash
make lint                        # hadolint + shellcheck (skips gracefully if absent)
bash -n rootfs/usr/local/bin/*   # quick syntax check of all scripts
docker compose config            # validate compose (needs .env populated)
```

## Manual test checklist

1. `make build` succeeds; `make lint` is clean.
2. `make up` with a valid `.env` → logs show: PUID/PGID setup, temporary daemon
   ready, account linked **once**, foreground daemon takes over.
3. `make status` reports the account as linked/syncing; files appear in
   `./data/<email>/`.
4. `docker inspect --format '{{.State.Health.Status}}' insync` → `healthy`.
5. `make restart` → the account is **not** re-authorized (idempotency holds);
   sync resumes from the persisted state in `./data/.config/Insync`.
6. `make manage-sync` / `make manage-ignore` open the ncurses TUIs.

## Coding conventions

- **Bash:** `#!/usr/bin/env bash`, `set -euo pipefail`, quote expansions, keep
  shared logic in `lib-insync.sh`. Scripts must pass `shellcheck -x`.
- **Never log secrets** (auth codes, proxy passwords). Use `require_var` to
  validate inputs without echoing them.
- **Run insync-headless as the unprivileged user** via `run_as_insync` (gosu);
  only privileged setup (usermod/chown) runs as root.
- **Keep changes idempotent** — the entrypoint runs on every container start.
- **Conventional Commits** for messages: `feat:`, `fix:`, `chore:`, `docs:`,
  `refactor:`, `test:`.

## Pull requests

1. Branch from `main`.
2. Make the change; run the lint + manual test checklist above.
3. Update `CHANGELOG.md` under `## [Unreleased]`.
4. Open the PR — CI builds the image (amd64) for validation; merges to `main`
   and tags `v*` publish to GHCR.
