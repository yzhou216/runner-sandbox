#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Rebuilds the derivation behind each LABEL of outputs.nix with
# `nix-store --realise --check` and, when an output differs, writes the text
# diffoscope reports between the output and the rebuilt one.
# Usage: check.sh NIXPKGS OUT LABEL...   (needs SYSTEM; nix, jq, diffoscope)
set -uo pipefail

nixpkgs=$(realpath "$1")
out=$2
shift 2
here=$(dirname "$(realpath "$0")")
mkdir -p "$out"

nix-instantiate --eval --json --strict --arg nixpkgs "$nixpkgs" \
  --argstr system "$SYSTEM" -A manifest "$here/outputs.nix" > "$out/outputs.json"
# Write the .drv files, which --eval does not
nix-instantiate --arg nixpkgs "$nixpkgs" --argstr system "$SYSTEM" -A drvs "$here/outputs.nix" > /dev/null

status=0
for label in "$@"; do
  drv=$(jq -r --arg l "$label" '.[$l].drv' "$out/outputs.json")
  slug=$(printf '%s' "$label" | tr '/#' '__')
  echo "::group::check $label $drv"
  # Make sure the outputs and the inputs exist, then rebuild
  nix-store --realise "$drv" > "$out/$slug.realised" 2> "$out/$slug.realise.log" || { tail -n 50 "$out/$slug.realise.log"; status=1; }
  grep -E '^these [0-9]+ derivations will be built' "$out/$slug.realise.log" || true
  start=$SECONDS
  nix-store --realise --check --keep-failed --log-lines 100 "$drv" > /dev/null 2> "$out/$slug.check.log"
  rc=$?
  echo "$label: exit $rc after $((SECONDS - start)) s" | tee -a "$out/results.txt"
  tail -n 15 "$out/$slug.check.log"
  if [ "$rc" -ne 0 ]; then
    status=1
    for o in $(jq -r --arg d "$drv" '.[] | select(.drv == $d) | .path' "$out/outputs.json"); do
      if [ -e "$o.check" ]; then
        diffoscope --text "$out/$slug.$(basename "$o").txt" --max-report-size 4000000 \
          --max-diff-block-lines 80 "$o" "$o.check" > /dev/null 2>&1
        echo "$o differs: $(wc -c < "$out/$slug.$(basename "$o").txt") bytes of diffoscope output" | tee -a "$out/results.txt"
        head -n 80 "$out/$slug.$(basename "$o").txt"
      fi
    done
  fi
  echo "::endgroup::"
done
exit "$status"
