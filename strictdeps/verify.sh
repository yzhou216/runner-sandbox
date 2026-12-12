#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: strictdeps/verify.sh <batch> <tree rev | patch:<name>>
# With patch:<name>, the tree is the chanRev source with strictdeps/trees/<name>.diff
# applied, so the tree needs no commit in a nixpkgs fork.
# Runs the verification of one batch and writes results/status.tsv (attribute and
# same, diff, fail, timeout, cmp-fail, or unbuilt), results/reports/<attr>.txt for each
# comparison, and results/logs/<attr>.log for each failed strict build.
set -uo pipefail
batch=$1 treeRev=$2
rev=$(cat strictdeps/rev)
args=(strictdeps/verify.nix --argstr batch "$batch" --argstr treeRev "$treeRev" --argstr chanRev "$rev" --arg override "${OVERRIDE:-false}" --arg structured "${STRUCTURED:-false}" --argstr hookRev "${HOOKS:-}")
mkdir -p results/reports results/logs
if [[ $treeRev == patch:* ]]; then
  diff=$PWD/strictdeps/trees/${treeRev#patch:}.diff
  src=$(nix-instantiate --eval --json -E "builtins.fetchTarball \"https://github.com/NixOS/nixpkgs/archive/$rev.tar.gz\"" | jq -r .) || exit 1
  dir=${RUNNER_TEMP:-/tmp}/strictdeps-tree/source
  rm -rf "$dir" && mkdir -p "${dir%/source}" && cp -R "$src" "$dir" && chmod -R u+w "$dir" || exit 1
  (cd "$dir" && git apply "$diff") || exit 1
  printf '%s on %s\n' "${treeRev#patch:}" "$rev" > results/tree.txt
  args+=(--argstr treePath "$dir")
fi
if ! command -v timeout > /dev/null; then
  # macOS has no timeout; alarm survives exec
  timeout() {
    local minutes=${1%m}
    shift
    perl -e 'alarm shift; exec @ARGV or die' "$((minutes * 60))" "$@"
  }
fi
nix-instantiate --eval --strict --json "${args[@]}" -A info > results/info.json || exit 1
start=$(date +%s)
timeout "${BUILD_MINUTES:-320}m" nix-build "${args[@]}" -A probes --keep-going --no-out-link -Q \
  --max-jobs "${MAX_JOBS:-3}" --cores "${CORES:-2}" --timeout "${DRV_SECONDS:-0}" > results/build.log 2>&1
echo "nix-build exit $? after $(( ($(date +%s) - start) / 60 )) minutes" | tee results/build-exit
jq -r 'to_entries[] | [.key, .value.strict, .value.cmpOut] | @tsv' results/info.json |
  while IFS=$'\t' read -r attr strict cmpOut; do
    if [ -e "$cmpOut/report" ]; then
      cp "$cmpOut/report" "results/reports/$attr.txt"
      if grep -q '^[<>]' "$cmpOut/report"; then status=diff; else status=same; fi
    elif nix-store -q --outputs "$strict" 2> /dev/null | xargs -r nix-store --check-validity 2> /dev/null; then
      status=cmp-fail
    elif grep -a -F "${strict#/nix/store/}" results/build.log | grep -a -q "timed out"; then
      status=timeout
    elif nix log "$strict" > "results/logs/$attr.log" 2> /dev/null && [ -s "results/logs/$attr.log" ]; then
      status=fail
    else
      rm -f "results/logs/$attr.log"
      status=unbuilt
    fi
    printf '%s\t%s\n' "$attr" "$status" | tee -a results/status.tsv
  done
grep -a -c 'STRICTDEPS-' results/build.log || true
