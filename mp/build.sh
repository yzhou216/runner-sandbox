#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the milestone $1 of mp/milestones.txt for at most BUDGET seconds,
# from the flake FLAKE and its Nixpkgs NIXPKGS.  The drv mode picks its
# derivations from $RUNNER_TEMP/closure.txt, which mp/plan.sh writes.  The
# full output goes to $RUNNER_TEMP/build-$1.log; the console gets the lines
# that name derivations or errors, with a time stamp, and then the end of the
# log of each failed derivation.  Exits 124 when the time runs out.
#
# The gcc of Nixpkgs' riscv64 bootstrap tools is a non-PIE executable linked
# at 0x10000.  Unpacking it, patchelf grows its RPATH and maps the moved
# headers one page lower, below the runner's vm.mmap_min_addr of 65536, so
# only root can run it (session ghc-bootstrap/2026-11-23-riscv64-nix, run
# 45090967386; NixOS/nixpkgs#514892).  The root mode therefore builds as root
# outside the sandbox, without build users, and hands the store back to the
# runner user afterwards.
set -uo pipefail
name=$1
here=$(dirname "$0")
line=$(grep -E "^$name " "$here/milestones.txt")
read -r _ mode jobs cores <<< "${line%%:*}"
read -ra args <<< "${line#*: }"
log=$RUNNER_TEMP/build-$name.log
: > "$log"
opts=(--keep-going -L --option max-jobs "$jobs" --option cores "$cores")

case $mode in
  root)
    targets=("${args[@]/#/$NIXPKGS#}")
    cmd=(sudo timeout --signal=INT --kill-after=5m "$BUDGET"
      env "PATH=$PATH" "NIX_SSL_CERT_FILE=$NIX_SSL_CERT_FILE"
      nix build --no-link "${opts[@]}" --option sandbox false --option build-users-group '' "${targets[@]}")
    ;;
  drv)
    pattern=$(IFS='|'; echo "${args[*]}")
    mapfile -t drvs < <(grep -E "^/nix/store/[a-z0-9]{32}-($pattern)\.drv\$" "$RUNNER_TEMP/closure.txt")
    if [ "${#drvs[@]}" -eq 0 ]; then
      echo "no derivation of the closure matches $pattern" >&2
      exit 1
    fi
    printf 'target %s\n' "${drvs[@]}"
    targets=("${drvs[@]/%/^*}")
    cmd=(timeout --signal=INT --kill-after=5m "$BUDGET" nix build --no-link "${opts[@]}" "${targets[@]}")
    ;;
  check)
    targets=("${args[@]/#/$FLAKE#checks.riscv64-linux.}")
    cmd=(timeout --signal=INT --kill-after=5m "$BUDGET" nix build --no-link "${opts[@]}" "${targets[@]}")
    ;;
  flake)
    cmd=(timeout --signal=INT --kill-after=5m "$BUDGET" nix flake check "${opts[@]}" "$FLAKE")
    ;;
  *)
    echo "unknown mode $mode" >&2
    exit 1
    ;;
esac

echo "+ ${cmd[*]}"
"${cmd[@]}" > "$log" 2>&1 &
pid=$!
tail -n +1 -F --pid="$pid" "$log" 2> /dev/null |
  { grep --line-buffered -E "^(building|error|these|  /nix/store)|^[^ >]+> .*(error:|Error [0-9]|ERROR|Segmentation fault|Killed)" || true; } |
  while IFS= read -r l; do printf '%(%T)T %s\n' -1 "$l"; done
status=0
wait "$pid" || status=$?
echo "nix exited with $status"
if [ "$mode" = root ]; then
  sudo chown -R "$(id -u):$(id -g)" /nix
fi

grep -oE "(builder for|Cannot build) '/nix/store/[^']*\.drv'" "$log" | cut -d "'" -f 2 | sort -u |
  while read -r drv; do
    echo "::group::log of $drv"
    nix log "$drv" 2> /dev/null | tail -n 150
    echo "::endgroup::"
  done
exit "$status"
