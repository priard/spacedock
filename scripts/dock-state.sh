#!/bin/bash
# Keep the entire query bounded by the caller's timeout. Never let a quiet
# IPC failure masquerade as a running service.
set -eo pipefail
command -v omarchy >/dev/null || exit 1
visibility=$(omarchy dock visibility | /usr/bin/head -c 64)
background=$(omarchy dock background | /usr/bin/head -c 64)
case "$visibility" in always|first-app|hidden|off) ;; *) exit 1 ;; esac
case "$background" in auto|glassy|none) ;; *) exit 1 ;; esac
loaded=false
if /usr/bin/timeout -k 1 2 omarchy-shell omarchy.dock refresh >/dev/null 2>&1; then
  loaded=true
fi
printf '%s\n' "$visibility" "$background" "$loaded"
omarchy plugin list --json | /usr/bin/head -c 524289
