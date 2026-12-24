#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Failure behaviour of engrave-piece.sh of the MutopiaProject checkout in
# the current directory, on scratch pieces under ftp/ZzTest.  Writes OUT.
# Usage (in nix develop): fail.sh OUT
set -o nounset -o pipefail
out=$1
mkdir -p "$out"
LILYPOND_VERSION=$(lilypond --version | sed -n -E '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
export LILYPOND_VERSION
mk() { # piece, header lines
  local p=ftp/ZzTest/$1
  shift
  mkdir -p "$p"
  { printf '\\version "2.26.0"\n\\header {\n'; printf '  %s\n' "$@"; printf '}\n{ c'"'"'4 }\n'; } >"$p/${p##*/}.ly"
}
mk unknown-with-composer 'composer = "X"' 'mutopiacomposer = "NoSuchKey"'
mk unknown-no-composer 'mutopiacomposer = "NoSuchKey"'
mk known 'mutopiacomposer = "BachJS"'
mk known-hash-no-composer 'mutopiacomposer = #"BachJS"'
mk known-hash-composer 'composer = "X"' 'mutopiacomposer = #"BachJS"'
mk unknown-hash-composer 'composer = "X"' 'mutopiacomposer = #"NoSuchKey"'
mk two-on-line 'composer = "X"' 'mutopiacomposer = "NoSuchKey" mutopiacomposer = "BachJS"'
mk multiline 'composer = "X"' '%{ mutopiacomposer = "Hidden1"' 'mutopiacomposer = "Hidden2" %} mutopiacomposer = "NoSuchKey"'
mkdir -p ftp/ZzTest/included && printf 'mutopiacomposer = "NoSuchKey"\n' >ftp/ZzTest/included/hdr.ily &&
  printf '\\version "2.26.0"\n\\header {\n  composer = "X"\n  \\include "hdr.ily"\n}\n{ c4 }\n' >ftp/ZzTest/included/included.ly
run() { # piece, label
  local p=ZzTest/$1 safe=$1 rc
  # Earlier output, which a failure must remove
  mkdir -p "$out/dist/$safe" "$out/ly/$safe" && touch "$out/dist/$safe/old" "$out/ly/$safe/old"
  build-aux/engrave-piece.sh "$p" "$out/dist/$safe" "$out/$safe.scm" "$out/$safe.log" "$out/ly/$safe" >"$out/$safe.stdout" 2>"$out/$safe.stderr"
  rc=$?
  printf '%-26s exit=%s status=%s dist=%s ly=%s meta.tmp=%s lilypond-ran=%s key-lines=[%s]\n' "$1" "$rc" \
    "$(sed -n 's/^ (status . \(.*\))$/\1/p' "$out/$safe.scm" 2>/dev/null)" \
    "$(ls "$out/dist/$safe" 2>/dev/null | tr '\n' ' ')" "$( [[ -e $out/ly/$safe ]] && echo yes || echo no)" \
    "$( [[ -e $out/$safe.scm.tmp ]] && echo yes || echo no)" \
    "$(grep -c 'warning\|Processing\|error' "$out/$safe.log")" \
    "$(grep -v '^$' "$out/$safe.log" | grep 'catalog/composers.scm\|no line of this form' | tr '\n' '|')"
}
for c in unknown-with-composer unknown-no-composer known known-hash-no-composer known-hash-composer unknown-hash-composer two-on-line multiline included; do run "$c"; done
# Broken catalog: earlier META kept? script stops?
cp catalog/composers.scm "$out/composers.scm.orig"
printf '(composer Broken\n' >>catalog/composers.scm
printf 'old meta\n' >"$out/known.scm"
run known
printf 'meta after broken catalog: %s\n' "$(head -c 40 "$out/known.scm")"
cat "$out/known.stderr"
# Catalog that loads with no entries: every key unknown
cp "$out/composers.scm.orig" catalog/composers.scm
guile --no-auto-compile -l catalog/schema.scm -l catalog/composers.scm -c '(display (length (composer-entries)))'; echo
