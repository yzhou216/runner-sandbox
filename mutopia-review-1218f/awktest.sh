#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: awktest.sh SCRIPT OUT NAME=COMMAND...
#
# Takes the awk program of the mutopiacomposer check out of the engraving
# script SCRIPT, writes test files with the cases of its comment and some
# more, and runs the program on them with each awk COMMAND, with BachJS as
# the only known key.  Writes the sorted output of each into OUT/NAME.txt
# and compares each with the first.
set -o errexit -o nounset -o pipefail
script=$1
out=$2
shift 2
mkdir -p -- "$out/files"
sed -n "/^unknown=\$(sources_under/,/^' | LC_ALL=C sort --unique)/p" "$script" | sed '1d;$d' >"$out/program.awk"
wc -l <"$out/program.awk"
f=$out/files
printf '%s\n' 'mutopiacomposer = "Unk01"' '  mutopiacomposer="Unk02"' '{mutopiacomposer = "Unk03"}' \
  'mutopiacomposer = #"Unk04"' 'mutopiacomposer = "Unk05a" mutopiacomposer = "BachJS"' \
  '% mutopiacomposer = "Unk06"' 'title = "x" % mutopiacomposer = "Unk07"' \
  '%{ mutopiacomposer = "Unk08" %} mutopiacomposer = "Unk08b"' '%{' 'mutopiacomposer = "Unk09"' '%}' \
  'subtitle = "100%" mutopiacomposer = "Unk10"' 'mutopiacomposer =' '  "Unk11"' \
  '#(begin ; mutopiacomposer = "Unk12"' '  #t)' '%%{ mutopiacomposer = "Unk13"' \
  'mutopiacomposer = ""' 'title = "a" %{ c %} mutopiacomposer = "Unk17"' \
  'xmutopiacomposer = "Unk18"' "$(printf '\tmutopiacomposer = "Unk19"')" 'mutopiacomposer = "Dvořák"' \
  'mutopiacomposer = "BachJS"' 'mutopiacomposer = "Unk20 with spaces"' >"$f/a.ly"
printf 'mutopiacomposer = "Unk14"\r\n%% mutopiacomposer = "Unk14b"\r\n' >"$f/b crlf.ily"
printf '%s\n' '%{ mutopiacomposer = "Unk16"' 'still in the comment mutopiacomposer = "Unk16x"' >"$f/c.lyi"
printf '%s\n' 'mutopiacomposer = "Unk16b"' >"$f/d.ly"
first=
for spec in "$@"; do
  name=${spec%%=*}
  cmd=${spec#*=}
  # shellcheck disable=SC2086
  KEYS=BachJS $cmd "$(cat "$out/program.awk")" "$f/a.ly" "$f/b crlf.ily" "$f/c.lyi" "$f/d.ly" >"$out/$name.raw" 2>"$out/$name.err" || printf '%s: exit %s\n' "$name" "$?"
  LC_ALL=C sort -u "$out/$name.raw" >"$out/$name.txt"
  if [[ -z $first ]]; then
    first=$name
    printf '== %s\n' "$name"
    cat "$out/$name.txt"
    cat "$out/$name.err"
  elif cmp -s "$out/$first.txt" "$out/$name.txt"; then
    printf '== %s: same as %s\n' "$name" "$first"
  else
    printf '== %s: DIFFERS from %s\n' "$name" "$first"
    diff "$out/$first.txt" "$out/$name.txt" || true
    cat "$out/$name.err"
  fi
done
