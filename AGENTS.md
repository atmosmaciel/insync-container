# AGENTS.md

This file provides guidance to AI coding agents when working with code in this repository.

## What this is

`insync-docker` containerizes [Insync](https://www.insynchq.com) (`insync-headless`,
a Google Drive sync client) exclusively for **Linux (`linux/amd64`)** Docker hosts
and Linux-based **NAS platforms** (with first-class **ZimaOS/CasaOS** support).
macOS is not supported. It is a **from-scratch rewrite** inspired by the
unmaintained `tiredofit/docker-insync` and `oneguynick/insync`.

> The parent workspace `CLAUDE.md` (`../CLAUDE.md`) documents those two *older*
> projects (`docker-insync/`, `insync/`). This repo shares **none** of their
> code or conventions and supersedes them. Do not carry over patterns from that
> file — notably: this project uses **tini** (not s6), the **signed-by keyring**
> from `apt.insync.io` (not the deprecated `apt-key`/`ACCAF35C`), a **bookworm**
> base (not buster/stretch), and `rootfs/` (not `install/`) as the overlay root.

## Sub Agents And Plugins LLM Usage

Always delegate specific tasks to specialized agents:

| Task                           | Agent                                                             |
|--------------------------------|-------------------------------------------------------------------|
| Python implementation          | `python-development`                                              |
| React/TS implementation        | `javascript-typescript:typescript-pro`, `:javascript-pro`         |
| Backend architecture           | `backend-development:backend-architect`                           |
| Code review                    | `comprehensive-review:code-reviewer`, `feature-dev:code-reviewer` |
| Security review                | `security-scanning:security-auditor`                              |
| Performance                    | `backend-development:performance-engineer`                        |
| Code exploration (>3 searches) | `Explore`                                                         |
| Technical documentation        | `documentation-generation:docs-architect`                         |
| Testing                        | `backend-development:test-automator`, `tdd-workflows:tdd-cycle`   |

**Standard flow:** implementation by the specialist agent → `code-reviewer` →
fixes by the original agent if there are findings.

## Build, run & lint

No compiler or test suite — the "source" is the `Dockerfile` plus the bash
scripts under `rootfs/`. Validate by building, linting, and running. `make help`
lists every task; the common ones:

```bash
make check-linux              # verify host OS is Linux (enforced by operational targets)
make build                    # docker build --platform linux/amd64 -t ghcr.io/atmosmaciel/insync-docker:latest .
make build TAG=dev            # override IMAGE/TAG (PLATFORM defaults to linux/amd64)
docker build --platform linux/amd64 --build-arg INSYNC_CODENAME=trixie -t insync-docker:trixie .

make up / down / restart      # docker compose lifecycle (restart verifies idempotent re-auth)
make logs                     # follow logs
make status                   # runs healthcheck.sh (get_status) in the live container
make authorize                # re-run idempotent account linking live
make shell                    # root shell in the container
make manage-sync ARGS=email   # selective-sync TUI; manage-ignore for the ignore list

make lint                     # hadolint + shellcheck -x (skip gracefully if absent)
bash -n rootfs/usr/local/bin/*   # quick syntax check of all scripts
```

Running requires a real `.env` (`cp .env.example .env`) with `INSYNC1_USERNAME`
and a **fresh** `INSYNC1_AUTH_CODE` (codes from <https://www.insynchq.com/auth>
expire fast and are single-use). The manual end-to-end checklist lives in
`CONTRIBUTING.md`.

## Architecture

**The `Dockerfile` is thin.** It installs `insync-headless` from `apt.insync.io`
then `COPY rootfs/ /`. So **a file's path under `rootfs/` is its path inside the
image** — `rootfs/usr/local/bin/entrypoint.sh` → `/usr/local/bin/entrypoint.sh`.
Edit scripts under `rootfs/` to change runtime behavior. The real logic is the
five scripts in `rootfs/usr/local/bin/`; the Dockerfile only installs packages,
creates the `insync` user, and overlays the tree.

**`tini` is PID1** (`ENTRYPOINT ["/usr/bin/tini", "--", entrypoint.sh]`), running
`entrypoint.sh`, whose `main()` lifecycle is:

1. `setup_user` — apply `PUID`/`PGID` to the `insync` user (`usermod`/`groupmod
   -o`); `chown -R /data` **only when the owner is wrong** (a recursive chown of
   a large sync tree on every boot would be wasteful).
2. `require_var INSYNC1_USERNAME` — at least one account must be configured.
3. `run_setup` — start a **temporary** daemon, `wait_for_daemon` (status polling,
   never a fixed sleep), `configure_proxy`, run `insync-authorize`, enable
   autostart, then `quit` and wait for the socket to release.
4. `run_custom_scripts` — run optional `*.sh` hooks from `CUSTOM_SCRIPTS_DIR`.
5. `exec gosu insync "$@"` — replace PID1 with the foreground daemon (the
   `CMD`, `insync-headless start --no-daemon`), so tini reaps it and forwards
   signals.

The temporary-daemon → authorize → quit → foreground-daemon dance exists because
`insync-headless` setup commands (`add_account`, `set_proxy`, `set_autostart`)
need a *running* daemon, but the container's main process must be the daemon
itself in the foreground.

**`/data` is the single persistent volume** — it holds both Insync's config (`/data/.config/Insync`) and the synced
files (`/data/<email>/`). Keep it and you
never re-authorize. `insync` is the runtime user's home.

**Multi-account model:** accounts are numbered env vars `INSYNC<N>_{USERNAME,
AUTH_CODE,DOWNLOAD}`, **contiguous from 1**. `insync-authorize` loops `i=1..N`
and **stops at the first missing `INSYNC<N>_USERNAME`** — a gap silently truncates
the list. It is **idempotent**: it snapshots `get_account_information` once and
skips already-linked accounts (matched with `grep -qwiF`, word-boundary, to avoid
`user@` matching `myuser@`). Unlinked accounts are warned about loudly but do **not** abort startup (crash-looping on a
NAS is worse UX than running degraded).

## Conventions (enforced by `make lint`)

- **Bash:** `#!/usr/bin/env bash` + `set -euo pipefail` at the top of every
  script; scripts must pass `shellcheck -x`. This shebang/strict-mode contract is
  also `lib-insync.sh`'s documented requirement for sourcers.
- **Shared logic lives in `lib-insync.sh`** (sourced, side-effect free beyond
  defining functions + loading `defaults.env`). Reuse its helpers rather than
  reimplementing: `log`/`log_warn`/`log_error` (structured `[insync-docker] <ts>
  <LEVEL>` lines, all to **stderr** so they never pollute command substitution),
  `die`, `require_var`, `run_as_insync`, `insync_status`, `wait_for_daemon`.
- **Privilege:** only root-only setup (`usermod`/`chown`) runs as root; **every**
  `insync-headless` call goes through `run_as_insync` (= `gosu insync`) so all
  account state stays owned by the runtime user. This holds even when
  `insync-authorize` is launched as root via `make authorize`/`docker exec`.
- **Never log secrets** — auth codes (`INSYNC<N>_AUTH_CODE`) and `PROXY_PASS`.
  Use `require_var` to validate without echoing. Known accepted leak: the Insync
  client only takes proxy creds as CLI args, so `PROXY_PASS` is briefly visible
  in the process cmdline (documented in `configure_proxy`).
- **Idempotency is mandatory** — `entrypoint.sh` and `insync-authorize` run on
  every container start; new logic must be safe to re-run.
- **Defaults are declared twice on purpose:** `Dockerfile` `ENV` and
  `rootfs/etc/insync-docker/defaults.env` mirror each other so scripts also work
  standalone (e.g. `make authorize` against a live container). `defaults.env`
  uses `: "${VAR:=default}"` (only fills unset vars) — env always wins. Keep them
  in sync when adding a variable.
- **Conventional Commits** (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`,
  `test:`); update `CHANGELOG.md` under `## [Unreleased]`.

## CI & release

`.github/workflows/build.yml`: PRs **build only** (validation, no push); pushes to
`main` and `v*` tags build **and push to GHCR**. `paths-ignore` skips `**.md` and
`assets/**`. Built for **`linux/amd64` only** (Zima is x86); arm64 is intentionally
out of scope (Insync ships an arm64 .deb — enabling it needs QEMU and is slower).
Dependabot proposes weekly base-image bumps. No network port is exposed; container
health is purely the daemon answering `get_status`.
