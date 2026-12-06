#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: strictdeps/run.sh <batch>
# Runs the probe of one batch and writes results/status.tsv (attribute and
# same, diff, fail, timeout, cmp-fail, or unbuilt), results/reports/<attr>.txt
# for each comparison, and results/logs/<attr>.log for each failed strict
# build.  A build that runs longer than DRV_SECONDS counts as timeout.
set -uo pipefail
batch=$1
rev=$(cat strictdeps/rev)
args=(strictdeps/probe.nix --argstr batch "$batch" --argstr rev "$rev")
mkdir -p results/reports results/logs
nix-instantiate --eval --strict --json "${args[@]}" -A info > results/info.json || exit 1
start=$(date +%s)
timeout "${BUILD_MINUTES:-320}m" nix-build "${args[@]}" -A probes --keep-going --no-out-link -Q \
  --max-jobs "${MAX_JOBS:-3}" --cores "${CORES:-2}" --timeout "${DRV_SECONDS:-2400}" > results/build.log 2>&1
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
