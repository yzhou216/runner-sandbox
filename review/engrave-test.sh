#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave-test.sh CHECKOUT RESULTS
#
# Adds scratch pieces to a checkout of MutopiaProject, runs
# build-aux/engrave-piece.sh on each with the LilyPond of the dev shell,
# and writes the exit status, metadata status, log, and outputs of each to
# RESULTS/summary.txt.  Each score has a failed bar check, so a warning in
# the log shows that LilyPond ran.

set -o nounset -o pipefail

mp=$(realpath -- "$1")
res=$(realpath -m -- "$2")
mkdir --parents -- "$res"
cd -- "$mp" || exit 1

piece() {
  mkdir --parents -- "ftp/$1"
  cat >"ftp/$1/$2"
}

# A: sets composer, unknown key
piece TestA/casea casea.ly <<'LY'
\version "2.26.0"
\header {
  title = "A"
  composer = "Someone"
  mutopiacomposer = "NopeA"
}
{ c''2 | c''2 }
LY
# B: takes the name from the catalog, unknown key
piece TestB/caseb caseb.ly <<'LY'
\version "2.26.0"
\header {
  title = "B"
  mutopiacomposer = "NopeB"
}
{ c''2 | c''2 }
LY
# C: sets composer, known #"KEY"
piece TestC/casec casec.ly <<'LY'
\version "2.26.0"
\header {
  title = "C"
  composer = "Someone"
  mutopiacomposer = #"BachJS"
}
{ c''2 | c''2 }
LY
# D: sets no composer, known #"KEY" only
piece TestD/cased cased.ly <<'LY'
\version "2.26.0"
\header {
  title = "D"
  mutopiacomposer = #"BachJS"
}
{ c''2 | c''2 }
LY
# E: as D, with an included file that has mutopiacomposer = "KEY"
piece TestE/casee casee-head.ily <<'LY'
\version "2.26.0"
\header {
  title = "E"
  mutopiacomposer = "BachJS"
}
LY
piece TestE/casee casee.ly <<'LY'
\version "2.26.0"
\include "casee-head.ily"
\header {
  mutopiacomposer = #"BachJS"
}
{ c''2 | c''2 }
LY
# F: sets composer, unknown key after a % in a string
piece TestF/casef casef.ly <<'LY'
\version "2.26.0"
\header {
  title = "F"
  composer = "Someone"
  subtitle = "100%" mutopiacomposer = "NopeF"
}
{ c''2 | c''2 }
LY

{
  printf 'checkout %s\n' "$(git rev-parse HEAD)"
  for p in TestA/casea TestB/caseb TestC/casec TestD/cased TestE/casee TestF/casef; do
    printf '\n=== %s\n' "$p"
    LILYPOND_VERSION=2.26.0 build-aux/engrave-piece.sh "$p" "$res/out/$p" "$res/meta/$p.meta" \
      "$res/logs/$p.log" "$res/ly/$p"
    printf 'exit %s\n' "$?"
    grep --no-filename '(status' -- "$res/meta/$p.meta" || printf 'no metadata\n'
    printf -- '--- log\n'
    cat -- "$res/logs/$p.log"
    printf -- '--- outputs\n'
    ls -- "$res/out/$p" 2>/dev/null || true
  done
  printf '\n=== published sources of TestE/casee\n'
  unzip -p -- "$res/out/TestE/casee/casee-lys.zip" casee/casee-head.ily || true
  printf -- '---\n'
  unzip -p -- "$res/out/TestE/casee/casee-lys.zip" casee/casee.ly || true
  # G: Guile cannot read the catalog
  printf '\n=== G: broken catalog/composers.scm, TestC/casec\n'
  cp -- catalog/composers.scm "$res/composers.scm.orig"
  printf '(composer Broken\n' >>catalog/composers.scm
  LILYPOND_VERSION=2.26.0 build-aux/engrave-piece.sh TestC/casec "$res/out/G" "$res/meta/G.meta" \
    "$res/logs/G.log" "$res/ly/G" 2>"$res/G.stderr"
  printf 'exit %s\n' "$?"
  [[ -e $res/meta/G.meta ]] && printf 'metadata written\n' || printf 'no metadata\n'
  head --lines=5 -- "$res/G.stderr"
  cp -- "$res/composers.scm.orig" catalog/composers.scm
} >"$res/summary.txt" 2>&1
cat -- "$res/summary.txt"
