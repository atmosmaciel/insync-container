# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.1](https://github.com/atmosmaciel/insync-container/compare/v1.0.0...v1.0.1) (2026-12-07)


### Documentation

* add server/NAS installation and daily usage guides under docs/ ([1796317](https://github.com/atmosmaciel/insync-container/commit/1796317ee17474e5c8817caca4f54cb2df9f5138))
* add server/NAS installation and daily usage guides under docs/ ([7871cba](https://github.com/atmosmaciel/insync-container/commit/7871cba7dde2865c7a136f860344e79751974383))

## 1.0.0 (2026-12-07)


### Features

* containerize insync-headless for Docker and ZimaOS ([1906f3b](https://github.com/atmosmaciel/insync-container/commit/1906f3b06aa68e06ac1be65e69aefee5df34b05e))
* enforce Linux-only (linux/amd64) support and migrate to Insync 3 Headless CLI ([18addcc](https://github.com/atmosmaciel/insync-container/commit/18addcc85403f06f25d608c466f50b5dcdb3cfd4))
* migrate runtime scripts and tooling to Insync 3 Headless CLI ([2094e25](https://github.com/atmosmaciel/insync-container/commit/2094e2582d1ab4f4f89003d5eb5fd05cc9a4ec6f))


### Bug Fixes

* apply code review hardening (med/low findings) ([2dc460d](https://github.com/atmosmaciel/insync-container/commit/2dc460dd5408e8f9b263b7d5c20fbddeef9383b8))
* **ci:** coerce build-push-action push input to strict boolean on pull_request ([3f7f928](https://github.com/atmosmaciel/insync-container/commit/3f7f928c3d6a9e2fe452037e8ef539c81d411e01))
* install lsb-release and procps for insync-headless postinst ([8ccf35c](https://github.com/atmosmaciel/insync-container/commit/8ccf35cb29e42cfe20a4b6f3853a8f099600932f))


### Dependencies & Build

* **deps:** Bump docker/build-push-action from 6 to 7 ([b84d8df](https://github.com/atmosmaciel/insync-container/commit/b84d8df67c827032a3634307fbf8a23eee344c2f))
* **deps:** Bump docker/build-push-action from 6 to 7 ([96911f0](https://github.com/atmosmaciel/insync-container/commit/96911f07c933cc53bea9b654e2c6046373b17132))
* **deps:** Bump docker/login-action from 3 to 4 ([ec9d731](https://github.com/atmosmaciel/insync-container/commit/ec9d731bd752cd52b90589708b7514829240d983))
* **deps:** Bump docker/login-action from 3 to 4 ([49b5503](https://github.com/atmosmaciel/insync-container/commit/49b550305f3efbb5f5cb0ded22525633db84ef85))
* **deps:** Bump docker/metadata-action from 5 to 6 ([8a963d1](https://github.com/atmosmaciel/insync-container/commit/8a963d1f2f2a10025d67e5be3a39edd845beec3a))
* **deps:** Bump docker/metadata-action from 5 to 6 ([bdf5b05](https://github.com/atmosmaciel/insync-container/commit/bdf5b050b75ba53ed45aaa997d1be398ccc1b9da))


### Documentation

* add CLAUDE.md with build, architecture, and conventions guidance ([cc2c089](https://github.com/atmosmaciel/insync-container/commit/cc2c089f20de5437ca3056827ef6333ff7e137e3))
* add CONTRIBUTING with local build and dev workflow ([1f60e8d](https://github.com/atmosmaciel/insync-container/commit/1f60e8d9147fdc4eb468ee7f5241183e5f574b17))
* convert CLAUDE.md to AGENTS.md and document Linux/NAS-only scope ([6217eff](https://github.com/atmosmaciel/insync-container/commit/6217effb77ce97cf45bb5c9657b4eebfd624b490))
* document release-please workflow in CONTRIBUTING and AGENTS.md ([54a5223](https://github.com/atmosmaciel/insync-container/commit/54a52234606f391ec05a8b22f4db15a5a4f35a9e))
* update documentation and changelog for Insync 3 Headless multi-cloud ([880107f](https://github.com/atmosmaciel/insync-container/commit/880107f952a03c2a70162ae88e641a04165fb426))

## [Unreleased]

### Added

- Initial release of `insync-container`.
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

[Unreleased]: https://github.com/atmosmaciel/insync-container/commits/main
