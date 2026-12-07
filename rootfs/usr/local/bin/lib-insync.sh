#!/usr/bin/env bash
# lib-insync.sh - shared helpers for insync-container scripts.
# Sourced, not executed. Keep it side-effect free beyond defining functions
# and loading defaults.
#
# Contract: sourcers MUST run under `set -euo pipefail`. die() relies on the
# caller honoring a non-zero exit, and the helpers assume unset vars are errors.

# Load internal defaults (idempotent; only fills unset vars).
if [[ -f /etc/insync-container/defaults.env ]]; then
    # shellcheck source=/dev/null
    source /etc/insync-container/defaults.env
fi

# ---------------------------------------------------------------------------
# Logging - structured single-line records: [insync-container] <ts> <LEVEL> <msg>
# Goes to stderr so it never pollutes command substitution of helpers.
# ---------------------------------------------------------------------------
_log() {
    local level="$1"; shift
    printf '[insync-container] %s %-5s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "${level}" "$*" >&2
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
# (these may hold credentials).
require_var() {
    local name="$1" desc="${2:-}"
    if [[ -z "${!name:-}" ]]; then
        die "Required variable ${name} is not set${desc:+ (${desc})}"
    fi
}

# validate_cloud CLOUD -> prints normalized gd | od | dx or aborts.
validate_cloud() {
    local cloud="${1,,}"
    case "${cloud}" in
        gd|od|dx)
            printf '%s\n' "${cloud}"
            ;;
        *)
            die "Unknown cloud provider '${1}' (expected gd|od|dx)"
            ;;
    esac
}

# normalize_export_option OPT -> prints LINK | MS_OFFICE | OPEN_DOCUMENT or aborts.
# Accepts both Insync 3 uppercase values and legacy lowercase/hyphenated forms.
normalize_export_option() {
    local raw="${1^^}"
    raw="${raw//-/_}"
    case "${raw}" in
        LINK|MS_OFFICE|OPEN_DOCUMENT)
            printf '%s\n' "${raw}"
            ;;
        *)
            die "Unknown export option '${1}' (expected LINK|MS_OFFICE|OPEN_DOCUMENT)"
            ;;
    esac
}

# run_as_insync CMD... - run a command as the unprivileged runtime user.
run_as_insync() {
    gosu "${INSYNC_USER}" "$@"
}

# insync_status - print current daemon status (as the runtime user).
# Returns the insync-headless exit code; output captured by callers.
insync_status() {
    run_as_insync insync-headless status 2>/dev/null
}

# wait_for_daemon [timeout_seconds]
# Polls `insync-headless status` until the daemon responds or timeout elapses.
# Returns 0 on success, 1 on timeout. Avoids brittle fixed sleeps.
wait_for_daemon() {
    local timeout="${1:-${INSYNC_DAEMON_TIMEOUT:-60}}"
    local start="${SECONDS}"
    while (( SECONDS - start < timeout )); do
        if insync_status >/dev/null 2>&1; then
            return 0
        fi
        sleep 2
    done
    return 1
}
