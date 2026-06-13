#!/usr/bin/env bash
# entrypoint.sh — insync-docker PID1 logic (invoked through tini).
#
# Lifecycle:
#   1. Apply PUID/PGID to the runtime user and fix ownership of /data.
#   2. Validate that at least one account is configured.
#   3. Configure the proxy.
#   4. Start a temporary daemon, wait for readiness (polling, not a fixed sleep),
#      authorize accounts idempotently, enable autostart, stop it cleanly.
#   5. Run optional custom hooks.
#   6. exec the long-running foreground daemon as the runtime user (becomes PID1
#      under tini, so signals and reaping are handled correctly).
set -euo pipefail

# shellcheck source=/usr/local/bin/lib-insync.sh
source /usr/local/bin/lib-insync.sh

# ---------------------------------------------------------------------------
# 1. Runtime user + data ownership (NAS/ZimaOS friendly).
# ---------------------------------------------------------------------------
setup_user() {
    local current_uid current_gid
    current_uid="$(id -u "${INSYNC_USER}")"
    current_gid="$(id -g "${INSYNC_USER}")"

    if [[ "${PGID}" != "${current_gid}" ]]; then
        log "Setting ${INSYNC_USER} group id ${current_gid} -> ${PGID}"
        groupmod -o -g "${PGID}" "${INSYNC_USER}"
    fi
    if [[ "${PUID}" != "${current_uid}" ]]; then
        log "Setting ${INSYNC_USER} user id ${current_uid} -> ${PUID}"
        usermod -o -u "${PUID}" "${INSYNC_USER}"
    fi

    mkdir -p "${INSYNC_DATA}/.config/Insync"
    # Only chown when ownership is wrong — recursive chown of a large synced
    # tree on every start would be needlessly expensive.
    local data_owner
    data_owner="$(stat -c '%u' "${INSYNC_DATA}")"
    if [[ "${data_owner}" != "${PUID}" ]]; then
        log "Fixing ownership of ${INSYNC_DATA} -> ${PUID}:${PGID}"
        chown -R "${PUID}:${PGID}" "${INSYNC_DATA}"
    fi
}

# ---------------------------------------------------------------------------
# 3. Proxy configuration.
# ---------------------------------------------------------------------------
configure_proxy() {
    local mode="${PROXY_MODE^^}"
    case "${mode}" in
        NONE|SYSTEM|"")
            run_as_insync insync-headless set_proxy NONE >/dev/null 2>&1 || true
            ;;
        HTTP|SOCKS4|SOCKS5)
            require_var PROXY_HOST "proxy hostname"
            require_var PROXY_PORT "proxy port"
            log "Configuring ${mode} proxy ${PROXY_HOST}:${PROXY_PORT}"
            # NOTE: insync-headless only accepts proxy credentials as CLI args,
            # so PROXY_PASS is briefly visible in this process's cmdline. There
            # is no stdin/file alternative in the client. We never log it.
            run_as_insync insync-headless set_proxy \
                "${mode}" "${PROXY_HOST}" "${PROXY_PORT}" \
                "${PROXY_USER:-}" "${PROXY_PASS:-}"
            ;;
        *)
            die "Unknown PROXY_MODE '${PROXY_MODE}' (expected NONE|HTTP|SOCKS4|SOCKS5)"
            ;;
    esac
}

# ---------------------------------------------------------------------------
# 4. One-time setup against a temporary daemon.
# ---------------------------------------------------------------------------
run_setup() {
    log "Starting temporary daemon for setup"
    run_as_insync insync-headless start >/dev/null 2>&1 || true

    if ! wait_for_daemon; then
        die "Insync daemon did not become ready within ${INSYNC_DAEMON_TIMEOUT}s"
    fi

    configure_proxy
    # insync-authorize orchestrates as root but runs every insync-headless call
    # through gosu, so all account state stays owned by the runtime user. This
    # matches how `make authorize` / `docker exec` invoke it (also as root).
    insync-authorize
    run_as_insync insync-headless set_autostart yes >/dev/null 2>&1 || true

    log "Stopping temporary daemon"
    run_as_insync insync-headless quit >/dev/null 2>&1 || true
    # Wait until the daemon stops answering, then a short grace so the kernel
    # fully releases its socket/lock before the foreground daemon binds it.
    local waited=0
    while run_as_insync insync-headless get_status >/dev/null 2>&1; do
        if (( waited >= 10 )); then
            log_warn "Temporary daemon still responding after ${waited}s; proceeding"
            break
        fi
        sleep 1
        waited=$(( waited + 1 ))
    done
    sleep 1
}

# ---------------------------------------------------------------------------
# 5. Optional user hooks.
# ---------------------------------------------------------------------------
run_custom_scripts() {
    [[ -d "${CUSTOM_SCRIPTS_DIR}" ]] || return 0
    local script
    for script in "${CUSTOM_SCRIPTS_DIR}"/*.sh; do
        [[ -e "${script}" ]] || continue
        log "Running custom script: ${script}"
        # shellcheck source=/dev/null
        bash "${script}" || log_warn "Custom script ${script} exited non-zero"
    done
}

main() {
    log "insync-docker starting (PUID=${PUID} PGID=${PGID} TZ=${TZ})"

    setup_user
    require_var INSYNC1_USERNAME "primary Google Drive account, e.g. user@gmail.com"
    run_setup
    run_custom_scripts

    log "Handing off to foreground daemon: $*"
    exec gosu "${INSYNC_USER}" "$@"
}

main "$@"
