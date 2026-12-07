# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Initial release of `insync-docker`.
- Debian bookworm-slim image installing `insync-headless` from the current
  `apt.insync.io` repository via a `signed-by` keyring.
- Non-root runtime user with configurable `PUID`/`PGID`; `/data` re-owned only
  when IDs change.
- `tini` as PID1; single `entrypoint.sh` lifecycle.
- Unlimited numbered multi-account support (`INSYNC<N>_*`) with idempotent
  authorization (`insync-authorize`).
- Proxy support (`NONE`/`HTTP`/`SOCKS4`/`SOCKS5`).
- Optional pre-start hooks from `/custom-scripts/*.sh`.
- Selective-sync and ignore-list wrappers (`manage-sync`, `manage-ignore`).
- Container `HEALTHCHECK` based on `get_status`.
- `docker-compose.yml` with a `x-casaos` block for ZimaOS/CasaOS app stores.
- `Makefile` with build/run/maintenance/lint targets.
- GitHub Actions workflow building on PRs and publishing amd64 images to GHCR
  on `main` and tags.
- `CONTRIBUTING.md` with local build, run, lint, and test instructions.
- CI `lint` job (shellcheck + hadolint) gating the build.
- `Makefile` `check-linux` guard enforcing Linux hosts for local tasks (rejecting
  macOS and other non-Linux hosts).
- `Makefile` `accounts` and `subscription` targets for Insync 3 Headless account
  inspection and Machine ID lookup.
- Multi-cloud support (`gd` Google Drive, `od` OneDrive, `dx` Dropbox) in
  `insync-authorize`, `defaults.env`, `Dockerfile`, and `docker-compose.yml`.

### Changed

- Pinned the Debian base image by digest for reproducible builds (Dependabot
  keeps it fresh).
- `wait_for_daemon` now measures elapsed time with `$SECONDS` for accurate
  timeout semantics.
- Migrated all runtime scripts (`entrypoint.sh`, `lib-insync.sh`,
  `insync-authorize`, `healthcheck.sh`, `manage-sync`, `manage-ignore`) from
  legacy Insync 1.x commands to the Insync 3 Headless CLI (`status`, `account
  list/add`, `set-proxy`, `selective-sync`, `ignore-rules`), interactive OAuth2
  PKCE linking, and `/data/.config/Insync-headless`.
- Scoped `Makefile` (`--platform linux/amd64`), `docker-compose.yml`
  (`platform: linux/amd64`), `Dockerfile` metadata, and documentation explicitly
  to Linux (`linux/amd64`) hosts and Linux-based NAS platforms, excluding macOS.
- Converted `CLAUDE.md` to `AGENTS.md` for agent-agnostic repository guidance.

### Removed

- `.DS_Store` entries from `.gitignore` and `.dockerignore`.
- Legacy Insync 1.x CLI invocations (`get_status`, `add_account`,
  `get_account_information`, `set_proxy`, `set_autostart`,
  `manage_selective_sync`, `manage_ignore_list`).

### Fixed

- `defaults.env` now mirrors the `Dockerfile` `ENV` for `PUID`, `PGID`, and `TZ`
  so scripts work standalone.
- `entrypoint.sh` validates `PUID`/`PGID` are integers and fails fast with a
  clear message instead of a cryptic `usermod`/`chown` error.

### Security

- The temporary setup daemon is now stopped via an `EXIT` trap, so a failing
  setup step can no longer leave a stale lock in the persistent `/data` config.
- Custom pre-start hooks are skipped (with a warning) unless owned by root and
  not group/other-writable, preventing a permissive mount from becoming a
  privilege vector.

[Unreleased]: https://github.com/atmosmaciel/insync-docker/commits/main
