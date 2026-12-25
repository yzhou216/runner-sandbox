#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: scratch.sh OUT MODE
#
# Run in the shell of nix develop at the root of a checkout of
# MutopiaProject.  Writes scratch pieces under ftp/ZReview, one for each
# case of the engrave-piece.sh bullet of the description of #1218, engraves
# them with make and a lilypond wrapper that records its calls, and writes
# the status, log, LilyPond calls, and files of each to OUT/report.txt.
# MODE head also tests a catalog that Guile cannot read and the stamps of
# list-pieces.sh before and after the catalog gains two keys.
set -o errexit -o nounset -o pipefail
out=${1:?usage: scratch.sh OUT MODE}
mode=${2:?usage: scratch.sh OUT MODE}
mkdir --parents -- "$out"
out=$(cd -- "$out" && pwd)

# Piece CASE with a header that sets composer when SETS is y, the header
# lines LINES, and the top-level lines TOP
piece() {
  local case=$1 sets=$2 lines=$3 top=${4:-}
  mkdir --parents -- "ftp/ZReview/$case"
  {
    printf '\\version "2.26.0"\n'
    printf '%s' "$top"
    printf '\\header {\n  title = "T %s"\n' "$case"
    [[ $sets != y ]] || printf '  composer = "C"\n'
    printf '%s\n}\n{ c'"'"'1 }\n' "$lines"
  } >"ftp/ZReview/$case/$case.ly"
}

# Fail before LilyPond runs
piece f1 y '  mutopiacomposer = "NoSuchKeyF1"'
piece f2 n '  mutopiacomposer = "NoSuchKeyF2"'
piece f3 y '  %{ c %} mutopiacomposer = "NoSuchKeyF3"'
piece f4 y '  %{ open
  still %} mutopiacomposer = "NoSuchKeyF4"'
piece f5 y '  mutopiacomposer = #"NoSuchKeyF5"'
piece f6 y '  mutopiacomposer = "NoSuchKeyF6" mutopiacomposer = "BachJS"'
piece f7 y '  \include "my header.ily"'
printf '%s\n' 'mutopiacomposer = "No Such Key F7"' >"ftp/ZReview/f7/my header.ily"
piece f8 y '' '#(define x
  ; mutopiacomposer = "NoSuchKeyF8"
  1)
'
# Pass
piece p1 y '  mutopiacomposer = #"BachJS"'
piece p1b y '  mutopiacomposer = "BachJS"'
piece p2 y '  % mutopiacomposer = "NoSuchKeyP2"'
piece p3 y '  subtitle = "S" % mutopiacomposer = "NoSuchKeyP3"'
piece p4 y '  %{
  mutopiacomposer = "NoSuchKeyP4"
  %}'
piece p5 y '  %{ mutopiacomposer = "NoSuchKeyP5" %} mutopiacomposer = "BachJS"'
piece p6 y '  subtitle = "100%" mutopiacomposer = "NoSuchKeyP6"'
piece p7 y '  subtitle = "S"mutopiacomposer = "NoSuchKeyP7"'
piece p8 y '  mutopiacomposer =
  "NoSuchKeyP8"'
piece p9 y '  mutopiacomposer
  = "NoSuchKeyP9"'
piece p10 y '  mutopiacomposer = \k' 'k = "NoSuchKeyP10"
'
# Fail after LilyPond runs, on the rule for a key that a score looked up
piece a1 n '  mutopiacomposer =
  "NoSuchKeyA1"'
piece a2 n '  mutopiacomposer
  = "NoSuchKeyA2"'
# Rule of the published source
piece r1 n '  mutopiacomposer = #"BachJS"'
piece r2 n '  mutopiacomposer = #"BachJS"'
printf '%s\n' '\header {' '  mutopiacomposer = "BachJS"' '}' >ftp/ZReview/r2/extra.ily

real=$(command -v lilypond)
mkdir --parents -- "$out/wrap"
cat >"$out/wrap/lilypond" <<EOF
#!/usr/bin/env bash
printf '%s\t%s\n' "\$PWD" "\$*" >>"$out/calls.txt"
exec "$real" "\$@"
EOF
chmod +x "$out/wrap/lilypond"
: >"$out/calls.txt"
PATH=$out/wrap:$PATH make --keep-going --jobs="$(nproc)" PIECES_UNDER=ZReview pieces >"$out/make.txt" 2>&1 || true

for meta in build/meta/ZReview/*.scm; do
  case=$(basename -- "$meta" .scm)
  printf '=== %s\n' "$case"
  sed --quiet 's/^ (status \. \([a-z]*\))$/status \1/p' "$meta"
  printf 'lilypond calls: %s\n' "$(grep --count -- "/$case"$'\t' "$out/calls.txt" || true)"
  printf 'log:\n'
  sed 's/^/  /' "build/logs/ZReview/$case.log"
  printf 'files: %s\n' "$(find "dist/ftp/ZReview/$case" -type f -printf '%f ' 2>/dev/null || true)"
done >"$out/report.txt"

if [[ -f dist/ftp/ZReview/r2/r2-lys.zip ]]; then
  for m in $(unzip -Z1 dist/ftp/ZReview/r2/r2-lys.zip); do
    printf '=== r2 published %s\n' "$m"
    unzip -p dist/ftp/ZReview/r2/r2-lys.zip "$m"
  done >>"$out/report.txt"
fi

if [[ $mode == head ]]; then
  cp -- catalog/composers.scm "$out/composers.scm.orig"
  LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
  LILYPOND_HASH=$(sha256sum <"$(command -v lilypond)" | cut --delimiter=' ' --fields=1)
  export LILYPOND_VERSION LILYPOND_HASH
  # Catalog that Guile cannot read
  printf '(\n' >>catalog/composers.scm
  set +o errexit
  build-aux/engrave-piece.sh ZReview/p1b "$out/g1/out" "$out/g1/meta.scm" "$out/g1/log.txt" "$out/g1/ly" >"$out/g1.stdout" 2>"$out/g1.stderr"
  printf 'g1 exit %s\n' "$?" >>"$out/report.txt"
  set -o errexit
  printf 'g1 meta: %s\n' "$(ls "$out/g1" 2>&1 | tr '\n' ' ')" >>"$out/report.txt"
  sed 's/^/  g1 stderr: /' "$out/g1.stderr" | tail --lines=5 >>"$out/report.txt"
  cp -- "$out/composers.scm.orig" catalog/composers.scm

  # Stamps of two pieces before and after the catalog gains their keys
  rm --recursive --force -- ftp/ZReview
  mkdir --parents -- ftp/ZReview/ln1 ftp/ZReview/ln2
  printf '%s\n' '\version "2.26.0"' '\header { composer = "C" mutopiacomposer = #"NewKeyX" }' '{ c'"'"'1 }' >ftp/ZReview/ln1/ln1.ly
  printf '%s\n' '\version "2.26.0"' '\header { composer = "C" mutopiacomposer %{ c %} = #"NewKeyY" }' '{ c'"'"'1 }' >ftp/ZReview/ln2/ln2.ly
  build-aux/list-pieces.sh "$out/st" >/dev/null
  cp --recursive -- "$out/st" "$out/st0"
  printf '%s\n' '(composer NewKeyX "New X" #:born 1900 #:died 1950)' '(composer NewKeyY "New Y" #:born 1900 #:died 1950)' >>catalog/composers.scm
  build-aux/list-pieces.sh "$out/st" >/dev/null
  cp -- "$out/composers.scm.orig" catalog/composers.scm
  for p in ln1 ln2; do
    printf '=== stamp %s\n' "$p"
    if cmp --silent -- "$out/st0/ZReview/$p.stamp" "$out/st/ZReview/$p.stamp"; then
      printf 'unchanged\n'
    else
      diff -- "$out/st0/ZReview/$p.stamp" "$out/st/ZReview/$p.stamp" || true
    fi
    grep --invert-match '^[0-9a-f]\{64\}  ' "$out/st/ZReview/$p.stamp" || true
  done >>"$out/report.txt"
fi
cat "$out/report.txt"
