#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: optest.sh (in a clone of the project at the head)
#
# Prints the value and type that LilyPond 2.26.0 gives the options part
# and paper-size when they come from -d on the command line, from
# --define-default, or from ly:set-option with a string.
set -o errexit -o nounset -o pipefail
cat >optest.ly <<'LY'
\version "2.26.0"
#(define (show name)
   (let ((v (ly:get-option name)))
     (format (current-error-port) "OPT ~a = ~s string? ~a symbol? ~a\n"
             name v (string? v) (symbol? v))))
#(show 'part)
#(show 'paper-size)
LY
cat >optest2.ly <<'LY'
\version "2.26.0"
#(ly:set-option 'part "dessus1")
\include "optest.ly"
LY
nix develop --command bash -c '
  lilypond --version | head -n 1
  for args in "-dpart=dessus1" "--define-default=part=dessus1" "-dpaper-size=letter" "--define-default=paper-size=letter" ""; do
    printf "## lilypond %s optest.ly\n" "$args"
    lilypond $args --output=/tmp/o1 optest.ly 2>&1 | grep -E "OPT|warning|error" || true
  done
  printf "## lilypond optest2.ly (ly:set-option with a string)\n"
  lilypond --output=/tmp/o2 optest2.ly 2>&1 | grep -E "OPT|warning|error" || true'
