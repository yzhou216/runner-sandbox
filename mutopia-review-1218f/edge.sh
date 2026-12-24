#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: edge.sh OUT
#
# Writes scratch pieces under ftp/BachJS/zz-edge-* of the checkout in the
# current directory, each with one case of the mutopiacomposer check, runs
# build-aux/engrave-piece.sh on each in the shell of nix develop, and
# writes the exit status, the status of the metadata, and the log of each
# into OUT.  The last case breaks catalog/composers.scm.
set -o errexit -o nounset -o pipefail
out=$1
mkdir -p -- "$out"
mk() {
  local id=$1 file=$2
  mkdir -p -- "ftp/BachJS/zz-edge-$id"
  cat >"ftp/BachJS/zz-edge-$id/$file"
}
head='\version "2.26.0"'
mk a a.ly <<E
$head
\header {
  title = "A"
  composer = "X"
  mutopiacomposer = "NoSuchKeyA"
}
{ c'1 }
E
mk b b.ly <<E
$head
\header {
  title = "B"
  mutopiacomposer = "NoSuchKeyB"
}
{ c'1 }
E
mk c c.ly <<E
$head
\header {
  title = "C"
  composer = "X"
  %{ c %} mutopiacomposer = "NoSuchKeyC"
}
{ c'1 }
E
mk d d.ly <<E
$head
\header {
  title = "D"
  composer = "X"
  mutopiacomposer = #"NoSuchKeyD"
}
{ c'1 }
E
mk e e.ly <<E
$head
\header {
  title = "E"
  composer = "X"
  mutopiacomposer = "NoSuchKeyE" mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk f 'f f.ly' <<E
$head
\header {
  title = "F"
  composer = "X"
  mutopiacomposer = "No Such Key F"
}
{ c'1 }
E
mk g g.ly <<E
$head
#(begin ; mutopiacomposer = "NoSuchKeyG"
  #t)
\header {
  title = "G"
  composer = "X"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk h1 h1.ly <<E
$head
\header {
  title = "H1"
  composer = "X"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk h2 h2.ly <<E
$head
\header {
  title = "H2"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk h3 h3.ly <<E
$head
\header {
  title = "H3"
  composer = "X"
  mutopiacomposer = #"BachJS"
}
{ c'1 }
E
mk i i.ly <<E
$head
\header {
  title = "I"
  composer = "X"
  % mutopiacomposer = "NoSuchKeyI"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk j j.ly <<E
$head
\header {
  title = "J" % mutopiacomposer = "NoSuchKeyJ"
  composer = "X"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk k k.ly <<E
$head
%{
mutopiacomposer = "NoSuchKeyK"
%}
\header {
  title = "K"
  composer = "X"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk l l.ly <<E
$head
\header {
  title = "L"
  composer = "X"
  %{ mutopiacomposer = "NoSuchKeyL" %} mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk m m.ly <<E
$head
\header {
  title = "M"
  composer = "X"
  subtitle = "100%" mutopiacomposer = "NoSuchKeyM"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
mk n n.ly <<E
$head
\header {
  title = "N"
  composer = "X"
  mutopiacomposer =
    "NoSuchKeyN"
}
{ c'1 }
E
mk o o.ly <<E
$head
\header {
  title = "O"
  mutopiacomposer = #"BachJS"
}
{ c'1 }
E
mk p p.ly <<E
$head
\header {
  title = "P"
  composer = "X"
  mutopiacomposer = "BachJS"
}
{ c'1 }
E
# shellcheck disable=SC2016
OUT=$out nix develop --command bash -c '
  set -o nounset -o pipefail
  export LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended "1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p")
  lilypond --version | head -n 1
  run() {
    local id=$1 rc=0
    build-aux/engrave-piece.sh "BachJS/zz-edge-$id" "$RUNNER_TEMP/e/dist/$id" "$RUNNER_TEMP/e/meta/$id.scm" "$OUT/$id.log" "$RUNNER_TEMP/e/ly/$id" >"$OUT/$id.out" 2>&1 || rc=$?
    local st=none
    [[ -e $RUNNER_TEMP/e/meta/$id.scm ]] && st=$(grep -E "^ ?\(status " "$RUNNER_TEMP/e/meta/$id.scm" | head -n 1)
    printf "== %s exit=%s meta=%s\n" "$id" "$rc" "$st"
    grep -n "no such key\|catalog\|composer" "$OUT/$id.log" | head -n 8 || true
    printf -- "-- first lines of log\n"; head -n 4 "$OUT/$id.log"
    tail -n 5 "$OUT/$id.out"
  }
  for id in a b c d e f g h1 h2 h3 i j k l m n o; do run "$id"; done
  # Break the catalog for the last case
  cp catalog/composers.scm "$RUNNER_TEMP/composers.scm.orig"
  printf "(composer BrokenX\n" >>catalog/composers.scm
  run p
  cp "$RUNNER_TEMP/composers.scm.orig" catalog/composers.scm
' 2>&1 | tee "$out/summary.txt"
