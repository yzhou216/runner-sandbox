#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the attributes given as arguments for SYSTEM (default riscv64-linux)
# from the Nixpkgs checkout in the current directory, for at most BUDGET
# seconds.  The full output goes to $RUNNER_TEMP/build.log; the console gets
# the lines that name derivations or errors, with a time stamp, and then the
# end of the log of each failed derivation.
set -uo pipefail

log=$RUNNER_TEMP/${LOG:-build.log}
: > "$log"
timeout --signal=INT --kill-after=5m "$BUDGET" \
  nix build --keep-going --no-link -L --argstr system "${SYSTEM:-riscv64-linux}" -f . "$@" \
  > "$log" 2>&1 &
pid=$!
tail -n +1 -F --pid="$pid" "$log" 2> /dev/null |
  { grep --line-buffered -E "^(building|error|copying path|these|  /nix/store)|^[^ >]+> .*(error:|Error [0-9]|ERROR|Segmentation fault|Killed)" || true; } |
  while IFS= read -r l; do printf '%(%T)T %s\n' -1 "$l"; done
status=0
wait "$pid" || status=$?
echo "nix build exited with $status"

grep -oE "(builder for|Cannot build) '/nix/store/[^']*\.drv'" "$log" | cut -d "'" -f 2 | sort -u |
  while read -r drv; do
    echo "::group::log of $drv"
    nix log "$drv" 2> /dev/null | tail -n 150
    echo "::endgroup::"
  done
exit "$status"
