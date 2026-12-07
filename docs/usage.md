# Daily Usage & Operations Guide

This guide covers day-to-day commands for operating **insync-container** once the
container is running. If you have not installed the container yet, start with
the [Server & NAS Installation Guide](installation.md).

All examples below assume the default container name `insync`.

## Checking Health, Status, and Logs

```bash
# Container health state reported by Docker:
docker inspect --format '{{.State.Health.Status}}' insync

# Current Insync daemon status (`insync-headless status`):
docker exec insync /usr/local/bin/healthcheck.sh

# Per-file sync status:
docker exec insync gosu insync insync-headless status -f /data/gdrive/path/to/file

# Follow container logs:
docker logs -f insync
```

## Managing Accounts

```bash
# List all linked cloud accounts:
docker exec insync gosu insync insync-headless account list

# Link another account interactively (gd=Google Drive, od=OneDrive, dx=Dropbox):
docker exec -it insync insync-authorize -c gd -p /data/gdrive-personal -e LINK
docker exec -it insync insync-authorize -c od -p /data/onedrive-work
docker exec -it insync insync-authorize -c dx -p /data/dropbox

# Remove an account:
docker exec insync gosu insync insync-headless account remove -c gd user@gmail.com
```

### Idempotent Account Slots via Environment Variables

If you declare numbered account hints in `docker-compose.yml` / `.env`
(`INSYNC1_USERNAME`, `INSYNC1_CLOUD`, `INSYNC1_PATH`, `INSYNC1_DOWNLOAD`,
contiguous from `1`), running `insync-authorize` with no arguments checks
`insync-headless account list`, skips any already-linked accounts, and starts
interactive OAuth2 PKCE linking only for unlinked slots:

```bash
docker exec -it insync insync-authorize
```

## Selective Sync (ncurses TUI)

Use `manage-sync` to pick which cloud folders sync locally. Always pass `-it`
because it launches an interactive ncurses interface:

```bash
# Single account:
docker exec -it insync manage-sync

# Multiple accounts (specify email and cloud provider):
docker exec -it insync manage-sync -a user@gmail.com -c gd
```

> **Note:** Unchecking a previously synced folder in selective sync removes the
> local copy from `/data` while keeping it in the cloud.

## Ignore Rules

Insync 3 Headless manages ignore rules via CLI subcommands (`list`, `add`,
`clear`) using `.gitignore`-style case-sensitive patterns:

```bash
# List current ignore rules:
docker exec insync manage-ignore -a user@gmail.com -c gd list

# Ignore files/folders by name or relative path:
docker exec insync manage-ignore -a user@gmail.com -c gd add '*.tmp' node_modules Photos/Private

# Clear all ignore rules for the account:
docker exec insync manage-ignore -a user@gmail.com -c gd clear
```

## Pausing, Resuming, Conflicts, and Errors

```bash
# Pause or resume syncing for all accounts:
docker exec insync gosu insync insync-headless pause
docker exec insync gosu insync insync-headless resume

# Inspect sync conflicts or errors:
docker exec insync gosu insync insync-headless conflict --help
docker exec insync gosu insync insync-headless error --help

# View or change Google Docs export format for a Google Drive account:
docker exec insync gosu insync insync-headless export-option -a user@gmail.com -c gd
docker exec insync gosu insync insync-headless export-option -a user@gmail.com -c gd MS_OFFICE
```

## Proxy Configuration

Set proxy variables in `docker-compose.yml` and recreate the container; the
entrypoint applies them via `insync-headless set-proxy` on every boot:

- `PROXY_MODE`: `NONE` (default), `SYSTEM`, `HTTP`, `HTTPS`, `SOCKS4`, or `SOCKS5`.
- `PROXY_HOST` and `PROXY_PORT`: required when `PROXY_MODE` is `HTTP`, `HTTPS`,
  `SOCKS4`, or `SOCKS5`.
- `PROXY_USER` and `PROXY_PASS`: optional credentials (never logged by the
  entrypoint).

Verify the active proxy setting inside a running container:

```bash
docker exec insync gosu insync insync-headless get-proxy
```

## Custom Pre-Start Hooks

Mount a directory at `/custom-scripts` (or override `CUSTOM_SCRIPTS_DIR`) to run
optional `*.sh` scripts before the foreground daemon starts. Because hooks run
as `root`, the entrypoint enforces two security checks and skips any script that
violates them:

- The script must be owned by `root` (`uid 0`).
- The script must not be writable by group or others (e.g. `chmod 755` or `700`).

## Troubleshooting

- **"Insync 3 Headless requires an interactive terminal for OAuth2 PKCE login":**
  you ran `insync-authorize` without a TTY. Add `-it`
  (`docker exec -it insync insync-authorize -c gd`).
- **Subscription shows trial or expired after assigning Machine ID:** run
  `docker exec insync gosu insync insync-headless subscription refresh` and
  confirm with `subscription show`.
- **Permission denied on synced files on the host/NAS:** match `PUID` and `PGID`
  to your Linux/NAS user and recreate the container (`docker compose up -d`).
  The entrypoint updates ownership of `/data` when `PUID` changes.
- **Container fails healthcheck after a sudden power loss:** inspect logs with
  `docker logs insync` and restart (`docker compose restart`). The entrypoint
  manages temporary daemon shutdown with an `EXIT` trap to prevent stale locks.
- **Running helper tasks directly from a cloned repo:** if you have the repo
  checked out on a Linux host, run `make help` for shortcuts (`make status`,
  `make accounts`, `make subscription`, `make authorize`, `make manage-sync`,
  `make manage-ignore`).
