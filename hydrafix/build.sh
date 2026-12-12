#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the attributes of hydrafix/jobs.txt that are listed for this runner's
# system, from the Nixpkgs tree at $REPO@$REV (any public GitHub repository,
# such as a fork holding the fix, or NixOS/nixpkgs at the base commit to
# reproduce the failure).
#
# jobs.txt has one "<system> <attribute>" pair per line; "#" starts a comment.
# A variant reads jobs-<variant>.txt instead when that file exists.
# Writes results/<variant>/summary.tsv and one log per attribute, and exits 1
# if any attribute failed.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
variant=${VARIANT:-fix}
jobs=$here/jobs.txt
[ ! -f "$here/jobs-$variant.txt" ] || jobs=$here/jobs-$variant.txt
out=$PWD/results/$variant-${SHARD:-0/1}
out=${out%/*}-${out##*/}
mkdir -p "$out" nixpkgs

curl -sSfL "https://github.com/$REPO/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs

system=$(nix-instantiate --eval --raw --expr builtins.currentSystem 2>/dev/null ||
  nix-instantiate --eval --expr builtins.currentSystem | tr -d '"')
nix config show sandbox || true
echo "system: $system  repo: $REPO  rev: $REV  variant: $variant"

# SHARD=i/n builds only this system's attributes whose index modulo n is i, so
# a matrix can split a long list over several runners.
shard=${SHARD:-0/1}
index=0

export NIXPKGS_ALLOW_UNFREE=1
status=0
: >"$out/summary.tsv"
while read -r sys attr _; do
  case $sys in '' | '#'*) continue ;; esac
  [ "$sys" = "$system" ] || continue
  index=$((index + 1))
  [ $(((index - 1) % ${shard#*/})) -eq "${shard%/*}" ] || continue
  start=$(date +%s)
  log=$out/$attr.log
  echo "::group::$attr"
  if nix-build nixpkgs -A "$attr" --no-out-link --keep-going \
    --timeout 10800 --max-silent-time 3600 >"$log" 2>&1; then
    result=ok
  else
    result=FAIL
    status=1
    tail -n 120 "$log"
  fi
  echo "::endgroup::"
  printf '%s\t%s\t%s\t%ss\n' "$system" "$attr" "$result" "$(($(date +%s) - start))" |
    tee -a "$out/summary.tsv"
done <"$jobs"
exit "$status"
