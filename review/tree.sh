#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs engrave-piece.sh of HEAD (MutopiaProject) up to and including its
# catalog key check, on every piece of shard K/N of the tree checked out
# in the current directory, after convert-ly as the build does.  Writes
# OUT/results.tsv: piece, status after the check, and the key lines.
# Usage (in nix develop): tree.sh HEAD K/N OUT
set -o errexit -o nounset -o pipefail
head=$1 shard=$2 out=$3
mkdir -p "$out"
LILYPOND_VERSION=$(lilypond --version | sed -n -E '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
export LILYPOND_VERSION
printf 'LilyPond %s\n' "$LILYPOND_VERSION"
# Head's scripts, with the engrave script cut after the check
rm -rf build-aux.head && mkdir build-aux.head
git archive "$head" build-aux | tar -x --strip-components=1 -C build-aux.head
line=$(grep -n '^# Options that include the catalog of composers' build-aux.head/engrave-piece.sh | cut -d: -f1)
{
  head -n "$((line - 1))" build-aux.head/engrave-piece.sh
  printf '%s\n' 'printf "RESULT\t%s\t%s\n" "$piece" "$status"' 'exit 0'
} >build-aux.head/check-only.sh
chmod +x build-aux.head/check-only.sh
tail -n 4 build-aux.head/check-only.sh
LILYPOND_HASH=x build-aux.head/list-pieces.sh "$out/stamps" "$shard" | tr ' ' '\n' | sed '/^$/d' >"$out/pieces.txt"
wc -l <"$out/pieces.txt"
export out
run() {
  local p=$1 safe=${1//\//_} r
  r=$(build-aux.head/check-only.sh "$p" "$out/x/$safe" "$out/meta/$safe.scm" "$out/logs/$safe.log" "$out/ly/$safe" 2>"$out/err-$safe.txt" | grep '^RESULT') || r="RESULT	$p	SCRIPT-ERROR"
  printf '%s\t%s\n' "$r" "$(grep 'has no such key' "$out/logs/$safe.log" | tr '\n' '|' || true)"
}
export -f run
xargs -P "$(nproc)" -I{} bash -c 'run "$@"' _ {} <"$out/pieces.txt" | LC_ALL=C sort >"$out/results.tsv"
rm -rf "$out/stamps" "$out/x" "$out/ly"
cut -f3 "$out/results.tsv" | sort | uniq -c
grep -c 'has no such key' "$out/results.tsv" || true
grep 'has no such key' "$out/results.tsv" || true
grep 'SCRIPT-ERROR' "$out/results.tsv" || true
