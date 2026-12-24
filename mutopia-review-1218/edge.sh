#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: edge.sh COMMIT
#
# Checks out COMMIT and runs build-aux/engrave-piece.sh on scratch
# pieces under ftp/Test, printing for each its exit code, its status,
# its log, and whether it wrote a PDF.  Writes edge.txt.
set -o errexit -o nounset -o pipefail
commit=$1
git fetch --quiet origin "$commit"
git checkout --quiet --detach "$commit"
music='{ c'"'"'4 d e f }'
mk() { # piece file content
  mkdir -p "ftp/Test/$1/$(dirname -- "$2")"
  printf '%s\n' "$3" >"ftp/Test/$1/$2"
}
hdr() { printf '\\version "2.26.0"\n\\header {\n  title = "T"\n%s\n}\n%s\n' "$1" "$music"; }
mk setscomposer setscomposer.ly "$(hdr '  composer = "Someone"
  mutopiacomposer = "NoSuchKey"')"
mk fromcatalog fromcatalog.ly "$(hdr '  mutopiacomposer = "NoSuchKey"')"
mk linecomment linecomment.ly "$(hdr '  mutopiacomposer = "BachJS"
  % mutopiacomposer = "NoSuchKey"')"
mk aftercode aftercode.ly "$(hdr '  mutopiacomposer = "BachJS" % mutopiacomposer = "NoSuchKey"')"
mk blockcomment blockcomment.ly "$(hdr '  mutopiacomposer = "BachJS"
%{
  mutopiacomposer = "NoSuchKey"
%}')"
mk spaces spaces.ly "$(printf '\\version "2.26.0"\n\\include "sub dir/x y.ily"\n%s' "$music")"
mk spaces "sub dir/x y.ily" '\header { composer = "Someone" mutopiacomposer="Two Words " }'
mk good good.ly "$(hdr '  mutopiacomposer = "BachJS"')"
mk twokeys twokeys.ly "$(hdr '  composer = "Someone"
  mutopiacomposer = "NoSuchKey" mutopiacomposer = "BachJS"')"
mk hashstring hashstring.ly "$(hdr '  composer = "Someone"
  mutopiacomposer = #"NoSuchKey"')"
mk percentstring percentstring.ly "$(hdr '  composer = "Someone"
  subtitle = "100%" mutopiacomposer = "NoSuchKey"')"
export LILYPOND_VERSION=2.26.0
{
  uname -a
  git log -1 --format='checkout %H %s'
  for p in setscomposer fromcatalog linecomment aftercode blockcomment spaces good twokeys hashstring percentstring; do
    rc=0
    LC_ALL=C nix develop --command build-aux/engrave-piece.sh "Test/$p" "out/$p" "meta/$p.scm" "logs/$p.log" "ly/$p" >"run-$p.txt" 2>&1 || rc=$?
    printf '== %s: exit %s, %s, pdf: %s\n' "$p" "$rc" "$(grep --only-matching '(status . [a-z]*)' "meta/$p.scm" || true)" \
      "$(find "out/$p" -name '*.pdf' 2>/dev/null | wc -l | tr -d ' ')"
    sed 's/^/   log: /' "logs/$p.log"
    sed 's/^/   out: /' "run-$p.txt"
  done
} 2>&1 | tee edge.txt
