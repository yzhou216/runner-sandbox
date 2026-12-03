#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs direnv's bash and zsh suites, as they are, again and again, first on
# an idle runner and then while `make dist` builds over and over, as the
# flake's dist check does when it builds next to the shell tests:
#
#   fixes/stress.sh SOURCE_DIR OUT_DIR [RUNS]
#
# The process-fork test fails when `direnv export` takes more than a second,
# so a slow runner can fail it whatever the source.  OUT_DIR/summary.tsv
# records each run with the scenario it stopped in.  It exits 1 if any run
# failed.
set -uo pipefail
src=$(cd "$1" && pwd) out=$(mkdir -p "$2" && cd "$2" && pwd) runs=${3:-10}
(cd "$src" && go build -o direnv .) || exit 1
cores=$(getconf _NPROCESSORS_ONLN)

suite() {
  local load=$1 shell=$2 i=$3 log
  log=$out/$load-$shell-$i.log
  if (cd "$src" && "$shell" "./test/direnv-test.$shell") > "$log" 2>&1; then
    printf '%s\t%s\t%s\tpass\t-\n' "$load" "$shell" "$i"
  else
    printf '%s\t%s\t%s\tFAIL\t%s\n' "$load" "$shell" "$i" \
      "$(grep '^## Testing' "$log" | tail -n 1)"
  fi | tee -a "$out/summary.tsv"
}

: > "$out/summary.tsv"
for i in 1 2 3; do
  for shell in bash zsh; do suite idle "$shell" "$i"; done
done

# The load: the release cross builds of `make dist`, in a copy of the source
# and with an empty build cache each time, as in the flake's dist check
copy=$(mktemp -d)
cp -R "$src/." "$copy/"
(
  while :; do
    go clean -cache
    make -C "$copy" -j"$cores" dist DISTDIR="$copy/dist-out" > /dev/null 2>&1
    echo "dist build done at $(date +%T)" >> "$out/load.log"
  done
) &
load=$!
sleep 20
for i in $(seq "$runs"); do
  for shell in bash zsh; do suite busy "$shell" "$i"; done
done
pkill -P "$load"
kill "$load"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### $src: runs that failed, of $((3 * 2)) idle and $((runs * 2)) next to make dist"
    echo '```'
    grep FAIL "$out/summary.tsv" || echo none
    echo '```'
  } >> "$GITHUB_STEP_SUMMARY"
fi
! grep -q FAIL "$out/summary.tsv"
