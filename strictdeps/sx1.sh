#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: strictdeps/sx1.sh <batch>
# Builds the rows of strictdeps/sx1/<batch>.json before and after the tree diff
# strictdeps/trees/sx1-<tree>.diff, which is applied to the strictdeps/rev source.
# Writes results/status.tsv (label, side, ok/fail/unbuilt/eval), results/logs/
# <label>.<side>.log (the build log, from nix log), results/build.log and, for rows
# with a "find" pattern, results/evidence/<label>.<side>.file (the matching file of
# the output); for eval rows, results/evidence/<label>.<side>.drv.json.
set -uo pipefail
batch=$1
rev=$(cat strictdeps/rev)
rows=strictdeps/sx1/$batch.json
mkdir -p results/logs results/evidence
src=$(nix-prefetch-url --unpack --print-path "https://github.com/NixOS/nixpkgs/archive/$rev.tar.gz" | tail -n 1) && [ -d "$src" ] || exit 1
roots='{}'
for t in $(jq -r '[.[].tree] | unique[]' "$rows"); do
  dir=${RUNNER_TEMP:-/tmp}/sx1-trees/$t/source
  rm -rf "$dir" && mkdir -p "${dir%/source}" && cp -R "$src" "$dir" && chmod -R u+w "$dir" || exit 1
  (cd "$dir" && git apply "$OLDPWD/strictdeps/trees/sx1-$t.diff") || exit 1
  echo "sx1-$t on $rev" >> results/tree.txt
  roots=$(jq -c --arg t "$t" --arg d "$dir" '. + {($t): $d}' <<< "$roots")
done
if ! command -v timeout > /dev/null; then
  # macOS has no timeout; alarm survives exec
  timeout() {
    local minutes=${1%m}
    shift
    perl -e 'alarm shift; exec @ARGV or die' "$((minutes * 60))" "$@"
  }
fi
args=(strictdeps/sx1.nix --argstr batch "$batch" --argstr chanRev "$rev" --argstr roots "$roots")
nix-instantiate --eval --strict --json "${args[@]}" -A info > results/info.json || exit 1
start=$(date +%s)
timeout "${BUILD_MINUTES:-320}m" nix-build "${args[@]}" -A builds --keep-going --no-out-link \
  --max-jobs "${MAX_JOBS:-2}" --cores "${CORES:-2}" > results/build.log 2>&1
echo "nix-build exit $? after $(( ($(date +%s) - start) / 60 )) minutes" | tee results/build-exit
# find is last: read collapses consecutive tabs, so an empty field in the middle
# would shift the drv paths into the wrong variables
jq -r 'to_entries[] | [.key, .value.mode, .value.before, .value.after, .value.find // ""] | @tsv' results/info.json |
  while IFS=$'\t' read -r label mode before after find; do
    for side in before after; do
      drv=$before
      [ "$side" = after ] && drv=$after
      if [ "$mode" = eval ]; then
        nix derivation show "$drv" > "results/evidence/$label.$side.drv.json" 2> /dev/null
        status=eval
      elif outs=$(nix-store -q --outputs "$drv" 2> /dev/null) && [ -n "$outs" ] && nix-store --check-validity $outs 2> /dev/null; then
        status=ok
      else
        status=fail
      fi
      if [ "$mode" = build ]; then
        if nix log "$drv" > "results/logs/$label.$side.log" 2> /dev/null && [ -s "results/logs/$label.$side.log" ]; then :
        else rm -f "results/logs/$label.$side.log"; [ "$status" = ok ] || status=unbuilt; fi
        if [ "$status" = ok ] && [ -n "$find" ]; then
          out=$(nix-store -q --outputs "$drv" | head -n 1)
          f=$(find "$out" -path "$find" -type f 2> /dev/null | head -n 1)
          [ -z "$f" ] || cp "$f" "results/evidence/$label.$side.file"
        fi
      fi
      printf '%s\t%s\t%s\n' "$label" "$side" "$status" | tee -a results/status.tsv
    done
  done
exit 0
