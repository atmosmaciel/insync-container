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

[Unreleased]: https://github.com/atmosmps/insync-docker/commits/main
