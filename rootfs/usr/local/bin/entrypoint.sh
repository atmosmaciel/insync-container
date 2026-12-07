#!/usr/bin/env bash
# entrypoint.sh - insync-container PID1 logic (invoked through tini).
#
# Lifecycle:
#   1. Apply PUID/PGID to the runtime user and fix ownership of /data.
#   2. Start a temporary daemon and wait for readiness (polling `status`).
#   3. Configure the proxy and report account link status (Insync 3 Headless
#      uses interactive OAuth2 PKCE via `insync-authorize` for first-time link).
#   4. Stop the temporary daemon cleanly.
#   5. Run optional custom hooks.
#   6. exec the long-running foreground daemon as the runtime user (becomes PID1
#      under tini, so signals and reaping are handled correctly).
set -euo pipefail

# shellcheck source=/usr/local/bin/lib-insync.sh
source /usr/local/bin/lib-insync.sh

# ---------------------------------------------------------------------------
# 1. Runtime user + data ownership (Linux/NAS friendly).
# ---------------------------------------------------------------------------
setup_user() {
    # Fail fast on non-numeric ids; otherwise usermod/chown would abort later
    # under `set -e` with a cryptic error.
    [[ "${PUID}" =~ ^[0-9]+$ ]] || die "PUID must be a non-negative integer, got: '${PUID}'"
    [[ "${PGID}" =~ ^[0-9]+$ ]] || die "PGID must be a non-negative integer, got: '${PGID}'"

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

    mkdir -p "${INSYNC_DATA}/.config/Insync-headless"
    # Only recursive-chown when /data ownership is wrong; a recursive chown of
    # a large synced NAS tree on every start would be needlessly expensive.
    local data_owner
    data_owner="$(stat -c '%u' "${INSYNC_DATA}")"
    if [[ "${data_owner}" != "${PUID}" ]]; then
        log "Fixing ownership of ${INSYNC_DATA} -> ${PUID}:${PGID}"
        chown -R "${PUID}:${PGID}" "${INSYNC_DATA}"
    else
        chown "${PUID}:${PGID}" "${INSYNC_DATA}/.config" "${INSYNC_DATA}/.config/Insync-headless"
    fi
}

# ---------------------------------------------------------------------------
# 2. Proxy configuration (Insync 3 Headless `set-proxy` syntax).
# ---------------------------------------------------------------------------
configure_proxy() {
    local mode="${PROXY_MODE^^}"
    case "${mode}" in
        NONE|"")
            run_as_insync insync-headless set-proxy NONE >/dev/null 2>&1 || true
            ;;
        SYSTEM)
            run_as_insync insync-headless set-proxy SYSTEM >/dev/null 2>&1 || true
            ;;
        HTTP|HTTPS|SOCKS4|SOCKS5)
            require_var PROXY_HOST "proxy hostname"
            require_var PROXY_PORT "proxy port"
            log "Configuring MANUAL ${mode} proxy ${PROXY_HOST}:${PROXY_PORT}"
            # NOTE: insync-headless only accepts proxy credentials as CLI args,
            # so PROXY_PASS is briefly visible in this process's cmdline. There
            # is no stdin/file alternative in the client. We never log it.
            if [[ -n "${PROXY_USER:-}" ]]; then
                run_as_insync insync-headless set-proxy \
                    MANUAL "${mode}" "${PROXY_HOST}" "${PROXY_PORT}" \
                    "${PROXY_USER}" "${PROXY_PASS:-}"
            else
                run_as_insync insync-headless set-proxy \
                    MANUAL "${mode}" "${PROXY_HOST}" "${PROXY_PORT}"
            fi
            ;;
        *)
            die "Unknown PROXY_MODE '${PROXY_MODE}' (expected NONE|SYSTEM|HTTP|HTTPS|SOCKS4|SOCKS5)"
            ;;
    esac
}

# ---------------------------------------------------------------------------
# 3. Account status check (non-blocking; linking is interactive PKCE in v3).
# ---------------------------------------------------------------------------
report_accounts() {
    local linked_accounts
    linked_accounts="$(run_as_insync insync-headless account list 2>/dev/null || true)"

    if [[ -z "${linked_accounts}" || "${linked_accounts}" == *"No accounts added yet"* ]]; then
        log_warn "No cloud accounts are linked yet."
        log_warn "Run interactive OAuth2 authorization once the container is up:"
        log_warn "  make authorize   (or: docker exec -it insync insync-authorize -c gd)"
        return 0
    fi

    # If numbered INSYNC<N>_USERNAME hints are provided, warn about any slot
    # that is not linked yet so the operator knows to run `make authorize`.
    local i=1 username_var username
    local unlinked=()
    while true; do
        username_var="INSYNC${i}_USERNAME"
        username="${!username_var:-}"
        [[ -z "${username}" ]] && break
        if ! grep -qwiF -- "${username}" <<<"${linked_accounts}"; then
            unlinked+=("${username}")
        fi
        i=$(( i + 1 ))
    done

    if (( ${#unlinked[@]} > 0 )); then
        log_warn "Configured account(s) not linked yet: ${unlinked[*]}"
        log_warn "Run: make authorize   (or: docker exec -it insync insync-authorize)"
    else
        log "Linked accounts detected in persistent state"
    fi
}

# ---------------------------------------------------------------------------
# 4. One-time setup against a temporary daemon.
# ---------------------------------------------------------------------------
run_setup() {
    log "Starting temporary daemon for setup"
    run_as_insync insync-headless start >/dev/null 2>&1 || true

    # Guarantee the temporary daemon is stopped even if a setup step dies under
    # `set -e`, so it never leaves a stale lock in the persistent /data config.
    # Cleared before the graceful shutdown below.
    trap 'run_as_insync insync-headless quit >/dev/null 2>&1 || true' EXIT

    if ! wait_for_daemon; then
        die "Insync daemon did not become ready within ${INSYNC_DAEMON_TIMEOUT}s"
    fi

    configure_proxy
    report_accounts

    log "Stopping temporary daemon"
    trap - EXIT
    run_as_insync insync-headless quit >/dev/null 2>&1 || true
    # Wait until the daemon stops answering, then a short grace so the kernel
    # fully releases its socket/lock before the foreground daemon binds it.
    local waited=0
    while run_as_insync insync-headless status >/dev/null 2>&1; do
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
    local script owner perms
    for script in "${CUSTOM_SCRIPTS_DIR}"/*.sh; do
        [[ -e "${script}" ]] || continue
        # These run as root, so refuse anything not owned by root or writable by
        # group/other; a permissive mount must not become a privilege vector.
        owner="$(stat -c '%u' "${script}")"
        perms="$(stat -c '%a' "${script}")"
        if [[ "${owner}" != "0" ]]; then
            log_warn "Skipping ${script}: not owned by root (uid ${owner})"
            continue
        fi
        if (( 8#${perms} & 0022 )); then
            log_warn "Skipping ${script}: group/other-writable (mode ${perms})"
            continue
        fi
        log "Running custom script: ${script}"
        # shellcheck source=/dev/null
        bash "${script}" || log_warn "Custom script ${script} exited non-zero"
    done
}

main() {
    local insync_ver
    insync_ver="$(insync-headless version 2>/dev/null || echo 'unknown')"
    log "insync-container starting (insync-headless=${insync_ver} PUID=${PUID} PGID=${PGID} TZ=${TZ})"

    setup_user
    run_setup
    run_custom_scripts

    log "Handing off to foreground daemon: $*"
    exec gosu "${INSYNC_USER}" "$@"
}

main "$@"
