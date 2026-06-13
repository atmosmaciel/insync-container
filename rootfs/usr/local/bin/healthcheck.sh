#!/usr/bin/env bash
# healthcheck.sh — container health probe.
# Insync exposes no network port, so health == the daemon answering get_status.
# Exit 0 = healthy, non-zero = unhealthy.
set -euo pipefail

# shellcheck source=/usr/local/bin/lib-insync.sh
source /usr/local/bin/lib-insync.sh

status="$(insync_status)" || exit 1
[[ -n "${status}" ]] || exit 1

# Surface the status line to `docker inspect` health logs.
printf '%s\n' "${status}"
