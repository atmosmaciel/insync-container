# AGENTS.md

This file provides guidance to AI coding agents when working with code in this repository.

## What this is

`insync-container` containerizes [Insync 3 Headless](https://www.insynchq.com/headless-for-linux)
(`insync-headless`, supporting Google Drive, OneDrive, and Dropbox) exclusively
for **Linux (`linux/amd64`)** Docker hosts and Linux-based **NAS platforms**
(with first-class **ZimaOS/CasaOS** support). macOS is not supported. It is a
**from-scratch rewrite** inspired by the unmaintained `tiredofit/docker-insync`
and `oneguynick/insync`.

> The parent workspace `CLAUDE.md` (`../CLAUDE.md`) documents those two *older*
> projects (`docker-insync/`, `insync/`). This repo shares **none** of their
> code or conventions and supersedes them. Do not carry over patterns from that
> file: this project uses **tini** (not s6), the **signed-by keyring** from
> `apt.insync.io` (not the deprecated `apt-key`/`ACCAF35C`), a **bookworm** base
> (not buster/stretch), **Insync 3 Headless CLI** (`status`, `account`,
> `set-proxy`, `selective-sync`, `ignore-rules`), and `rootfs/` (not `install/`)
> as the overlay root.

## Sub Agents And Plugins LLM Usage

Always delegate specific tasks to specialized agents:

| Task                            | Agent                                                             |
|---------------------------------|-------------------------------------------------------------------|
| Python implementation           | `python-development`                                              |
| React/TS implementation         | `javascript-typescript:typescript-pro`, `:javascript-pro`         |
| Backend architecture            | `backend-development:backend-architect`                           |
| Code review                     | `comprehensive-review:code-reviewer`, `feature-dev:code-reviewer` |
| Security review                 | `security-scanning:security-auditor`                              |
| Performance                     | `backend-development:performance-engineer`                        |
| Code exploration (>3 searches)  | `Explore`                                                         |
| Technical documentation         | `documentation-generation:docs-architect`                         |
| Testing                         | `backend-development:test-automator`, `tdd-workflows:tdd-cycle`   |

**Standard flow:** implementation by the specialist agent -> `code-reviewer` ->
fixes by the original agent if there are findings.

## Build, run & lint

No compiler or test suite; the "source" is the `Dockerfile` plus the bash
scripts under `rootfs/`. Validate by building, linting, and running. `make help`
lists every task; the common ones:

```bash
make check-linux              # verify host OS is Linux (enforced by operational targets)
make build                    # docker build --platform linux/amd64 -t ghcr.io/atmosmaciel/insync-container:latest .
make build TAG=dev            # override IMAGE/TAG (PLATFORM defaults to linux/amd64)
docker build --platform linux/amd64 --build-arg INSYNC_CODENAME=trixie -t insync-container:trixie .

make up / down / restart      # docker compose lifecycle (restart verifies persisted state)
make logs                     # follow logs
make status                   # runs healthcheck.sh (`insync-headless status`) in the live container
make accounts                 # runs `insync-headless account list`
make subscription             # runs `insync-headless subscription show` (prints Machine ID)
make authorize                # interactive OAuth2 PKCE linking (`ARGS="-c gd|od|dx -p /data/..."`)
make shell                    # root shell in the container
make manage-sync ARGS="-a email -c gd"       # selective-sync ncurses TUI
make manage-ignore ARGS="-a email -c gd list" # ignore-rules CLI

make lint                     # hadolint + shellcheck -x (skip gracefully if absent)
bash -n rootfs/usr/local/bin/*   # quick syntax check of all scripts
```

Insync 3 Headless (`3.2.12`) uses interactive **OAuth2 PKCE** for account
linking (`insync-headless account add` generates a per-session `code_challenge`
URL and prompts on stdin for the auth code; there is no `-a` flag). Therefore
the container boots cleanly without pre-linked accounts and operators link
accounts interactively with `make authorize` (`docker exec -it`). The manual
end-to-end checklist lives in `CONTRIBUTING.md`.

## Architecture

**The `Dockerfile` is thin.** It installs `insync-headless` (Insync 3 Headless,
currently `3.2.12.10784-buster`) from `apt.insync.io` then `COPY rootfs/ /`. So
**a file's path under `rootfs/` is its path inside the image**
(`rootfs/usr/local/bin/entrypoint.sh` -> `/usr/local/bin/entrypoint.sh`).
Edit scripts under `rootfs/` to change runtime behavior. The real logic is the
six scripts in `rootfs/usr/local/bin/`; the Dockerfile only installs packages,
creates the `insync` user, and overlays the tree.

**`tini` is PID1** (`ENTRYPOINT ["/usr/bin/tini", "--", entrypoint.sh]`), running
`entrypoint.sh`, whose `main()` lifecycle is:

1. `setup_user` - apply `PUID`/`PGID` to the `insync` user (`usermod`/`groupmod
   -o`), create `/data/.config/Insync-headless`, and `chown -R /data` **only
   when the owner is wrong** (otherwise only non-recursive chown of
   `/data/.config` and `/data/.config/Insync-headless`).
2. `run_setup` - start a **temporary** daemon, `wait_for_daemon` (polls
   `insync-headless status`, never a fixed sleep), `configure_proxy`
   (`set-proxy`), `report_accounts` (`account list`, non-blocking warning if
   unlinked), then `quit` and wait for the socket to release (guarded by an
   `EXIT` trap).
3. `run_custom_scripts` - run optional `*.sh` hooks from `CUSTOM_SCRIPTS_DIR`
   (only if owned by root and not group/other-writable).
4. `exec gosu insync "$@"` - replace PID1 with the foreground daemon (the
   `CMD`, `insync-headless start --no-daemon`), so tini reaps it and forwards
   signals.

The temporary-daemon -> setup -> quit -> foreground-daemon dance exists because
`insync-headless` setup commands (`set-proxy`, `account list`) need a *running*
daemon, while the container's main process must be the daemon itself in the
foreground.

**`/data` is the single persistent volume:** it holds both Insync 3 Headless's
config (`/data/.config/Insync-headless`) and the synced files. Keep it and you
never re-authorize. `/data` is the runtime user's home directory.

**Multi-cloud & multi-account model:** Insync 3 Headless supports Google Drive
(`gd`), OneDrive (`od`), and Dropbox (`dx`). `insync-authorize` supports both
direct CLI flags (`-c`, `-p`, `-e`) and optional numbered env slots
(`INSYNC<N>_{USERNAME,CLOUD,PATH,DOWNLOAD}`, contiguous from 1). In slot mode it
is **idempotent**: it snapshots `insync-headless account list` once and skips
already-linked accounts (matched with `grep -qwiF`, word-boundary, to avoid
`user@` matching `myuser@`).

## Conventions (enforced by `make lint`)

- **Bash:** `#!/usr/bin/env bash` + `set -euo pipefail` at the top of every
  script; scripts must pass `shellcheck -x`. This shebang/strict-mode contract is
  also `lib-insync.sh`'s documented requirement for sourcers.
- **Shared logic lives in `lib-insync.sh`** (sourced, side-effect free beyond
  defining functions + loading `defaults.env`). Reuse its helpers rather than
  reimplementing: `log`/`log_warn`/`log_error` (structured `[insync-container] <ts>
  <LEVEL>` lines, all to **stderr** so they never pollute command substitution),
  `die`, `require_var`, `validate_cloud`, `normalize_export_option`,
  `run_as_insync`, `insync_status`, `wait_for_daemon`.
- **Privilege:** only root-only setup (`usermod`/`chown`) runs as root; **every**
  `insync-headless` call goes through `run_as_insync` (= `gosu insync`) so all
  account state stays owned by the runtime user. This holds even when
  `insync-authorize` is launched as root via `make authorize`/`docker exec`.
- **Never log secrets:** auth codes and `PROXY_PASS`. Use `require_var` to
  validate without echoing. Known accepted leak: `insync-headless set-proxy`
  only takes proxy creds as CLI args, so `PROXY_PASS` is briefly visible in the
  process cmdline (documented in `configure_proxy`).
- **Idempotency is mandatory:** `entrypoint.sh` and `insync-authorize` run on
  every container start / re-invocation; new logic must be safe to re-run.
- **Defaults are declared twice on purpose:** `Dockerfile` `ENV` and
  `rootfs/etc/insync-container/defaults.env` mirror each other so scripts also work
  standalone (e.g. `make authorize` against a live container). `defaults.env`
  uses `: "${VAR:=default}"` (only fills unset vars); env always wins. Keep them
  in sync when adding a variable.
- **Conventional Commits** (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`,
  `test:`): `release-please` generates `CHANGELOG.md` and semver bumps from
  commit subjects automatically.

## CI & release

- `.github/workflows/build.yml`: PRs **build only** (validation, no push);
  pushes to `main`, `v*` tags, manual `workflow_dispatch`, and `workflow_call`
  invocations from `release-please.yml` build **and push to GHCR**. Built for
  **`linux/amd64` only** because official Insync Headless only ships 64-bit x86
  Linux packages.
- `.github/workflows/release-please.yml`: runs `googleapis/release-please-action@v5`
  using `release-please-config.json` and `.release-please-manifest.json`
  (`release-type: simple`). On push to `main`, it maintains a Release PR
  updating `CHANGELOG.md`; merging that PR creates the `vX.Y.Z` tag and GitHub
  Release, then invokes `build.yml` via `workflow_call` to publish semver tags
  (`:X.Y.Z`, `:X.Y`, `:latest`) without requiring a PAT.
- Dependabot proposes weekly base-image and GitHub Actions bumps. No network
  port is exposed; container health is purely the daemon answering
  `insync-headless status`.
