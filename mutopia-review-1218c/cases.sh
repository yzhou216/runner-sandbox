#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: cases.sh DIR
#
# Writes scratch pieces under DIR, one per case of the mutopiacomposer
# check of engrave-piece.sh, and DIR/expected.txt with the status that
# each should get.  Unknown keys are Nobody, No Body, and the empty key;
# BachJS is known.  A case named f-* should fail, p-* should pass, and
# x-* probes a form that the check's comment does not name.
set -o errexit -o nounset -o pipefail
dir=$1
mkdir -p -- "$dir"
: >"$dir/expected.txt"
# piece NAME EXPECTED HEADER-LINES
piece() {
  local name=$1 expected=$2 header=$3
  mkdir -p -- "$dir/$name"
  printf '\\version "2.26.0"\n\\header {\n  title = "Case %s"\n%s\n}\n\\score { { c'"'"'4 } \\layout { } \\midi { } }\n' \
    "$name" "$header" >"$dir/$name/$name.ly"
  printf '%s %s\n' "$name" "$expected" >>"$dir/expected.txt"
}
c='  composer = "Someone"'
piece f-composer failed "$c"$'\n''  mutopiacomposer = "Nobody"'
piece f-catalog failed '  mutopiacomposer = "Nobody"'
piece f-after-block failed "$c"$'\n''  %{ c %} mutopiacomposer = "Nobody"'
piece f-hash failed "$c"$'\n''  mutopiacomposer = #"Nobody"'
piece f-first-of-two failed "$c"$'\n''  mutopiacomposer = "Nobody" mutopiacomposer = "BachJS"'
piece f-brace failed "$c"$'\n''  dummy = "x" }'$'\n''\header {mutopiacomposer="Nobody"'
piece f-tab failed "$c"$'\n\t''mutopiacomposer	=	"Nobody"'
piece f-empty failed "$c"$'\n''  mutopiacomposer = ""'
piece f-trailing-space failed "$c"$'\n''  mutopiacomposer = "BachJS "'
piece p-known ok '  mutopiacomposer = "BachJS"'
piece p-known-composer ok "$c"$'\n''  mutopiacomposer = "BachJS"'
piece p-known-hash-composer ok "$c"$'\n''  mutopiacomposer = #"BachJS"'
piece p-line ok "$c"$'\n''  % mutopiacomposer = "Nobody"'$'\n''  mutopiacomposer = "BachJS"'
piece p-after-code ok "$c"$'\n''  subtitle = "x" % mutopiacomposer = "Nobody"'
piece p-double-percent ok "$c"$'\n''  %%{ mutopiacomposer = "Nobody"'
piece p-block-multi ok "$c"$'\n''  %{'$'\n''  mutopiacomposer = "Nobody"'$'\n''  %}'
piece p-block-before-known ok "$c"$'\n''  %{ mutopiacomposer = "Nobody" %} mutopiacomposer = "BachJS"'
piece p-percent-string ok "$c"$'\n''  subtitle = "100%" mutopiacomposer = "Nobody"'
piece p-other-field ok "$c"$'\n''  mutopiacomposerx = "Nobody"'$'\n''  xmutopiacomposer = "Nobody"'
piece x-multiline probe "$c"$'\n''  mutopiacomposer ='$'\n''    "Nobody"'
piece x-scheme-comment probe "$c"$'\n''  zz = #(string-append ; mutopiacomposer = "Nobody"'$'\n''    "a")'
piece x-string-block probe "$c"$'\n''  subtitle = "a %{ b"'$'\n''  mutopiacomposer = "Nobody"'
piece x-hash-catalog probe '  mutopiacomposer = #"BachJS"'
# Unknown key in an included file whose name has spaces, in a piece whose
# own file sets composer
mkdir -p -- "$dir/f-spaces/f-spaces-lys"
printf '\\version "2.26.0"\n\\include "my part.ily"\n\\header {\n  title = "Case f-spaces"\n  composer = "Someone"\n}\n\\score { { c'"'"'4 } \\layout { } \\midi { } }\n' \
  >"$dir/f-spaces/f-spaces-lys/f-spaces.ly"
printf '\\version "2.26.0"\n\\header {\n  mutopiacomposer = "No Body"\n}\n' >"$dir/f-spaces/f-spaces-lys/my part.ily"
printf 'f-spaces failed\n' >>"$dir/expected.txt"
