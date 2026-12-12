#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Helpers shared by the verification scripts.

# Print a message with a time stamp
log() { printf '%s %s\n' "$(date -u +%T)" "$*"; }

# Start N busy loops and remember their process IDs in LOAD_PIDS
start_load() {
  LOAD_PIDS=()
  for _ in $(seq "$1"); do
    (while :; do :; done) &
    LOAD_PIDS+=($!)
  done
  log "started ${#LOAD_PIDS[@]} busy loops"
}

stop_load() {
  kill "${LOAD_PIDS[@]}" 2> /dev/null || true
  wait "${LOAD_PIDS[@]}" 2> /dev/null || true
  log "stopped the busy loops"
}

# Rebuild ATTR of the nixpkgs at DIR and compare with the stored output.  Nix
# exits non-zero when the outputs differ.  The result is logged and returned.
rebuild() {
  local dir=$1 attr=$2 label=$3 status=0
  shift 3
  log "rebuild $label: $*"
  nix build -L --rebuild --keep-failed --no-link -f "$dir" "$attr" "$@" \
    > "$OUT/$label.log" 2>&1 || status=$?
  grep -E 'differs|may not be deterministic' "$OUT/$label.log" | head -3 || true
  log "rebuild $label exit status $status"
  return "$status"
}
