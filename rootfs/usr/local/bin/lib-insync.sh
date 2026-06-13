#!/usr/bin/env bash
# lib-insync.sh — shared helpers for insync-docker scripts.
# Sourced, not executed. Keep it side-effect free beyond defining functions
# and loading defaults.
#
# Contract: sourcers MUST run under `set -euo pipefail`. die() relies on the
# caller honoring a non-zero exit, and the helpers assume unset vars are errors.

# Load internal defaults (idempotent; only fills unset vars).
if [[ -f /etc/insync-docker/defaults.env ]]; then
    # shellcheck source=/dev/null
    source /etc/insync-docker/defaults.env
fi

# ---------------------------------------------------------------------------
# Logging — structured single-line records: [insync-docker] <ts> <LEVEL> <msg>
# Goes to stderr so it never pollutes command substitution of helpers.
# ---------------------------------------------------------------------------
_log() {
    local level="$1"; shift
    printf '[insync-docker] %s %-5s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "${level}" "$*" >&2
}
log()       { _log "INFO" "$@"; }
log_warn()  { _log "WARN" "$@"; }
log_error() { _log "ERROR" "$@"; }

# Abort with a message and non-zero status.
die() {
    log_error "$@"
    exit 1
}

# require_var VAR_NAME "human description"
# Fails if the named variable is unset or empty. Never echoes the value
# (these may hold auth codes / credentials).
require_var() {
    local name="$1" desc="${2:-}"
    if [[ -z "${!name:-}" ]]; then
        die "Required variable ${name} is not set${desc:+ (${desc})}"
    fi
}

# run_as_insync CMD... — run a command as the unprivileged runtime user.
run_as_insync() {
    gosu "${INSYNC_USER}" "$@"
}

# insync_status — print current daemon status (as the runtime user).
# Returns the insync-headless exit code; output captured by callers.
insync_status() {
    run_as_insync insync-headless get_status 2>/dev/null
}

# wait_for_daemon [timeout_seconds]
# Polls get_status until the daemon responds or the timeout elapses.
# Returns 0 on success, 1 on timeout. Avoids brittle fixed sleeps.
wait_for_daemon() {
    local timeout="${1:-${INSYNC_DAEMON_TIMEOUT:-60}}"
    local elapsed=0
    while (( elapsed < timeout )); do
        if insync_status >/dev/null 2>&1; then
            return 0
        fi
        sleep 2
        elapsed=$(( elapsed + 2 ))
    done
    return 1
}
