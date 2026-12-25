#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs engrave-piece.sh of the checked-out head on scratch pieces under
# ftp/BachJS/zz-*, inside nix develop.  OUT is an absolute directory.
set -o errexit -o nounset -o pipefail
out=$1
mkdir -p "$out"
export LILYPOND_VERSION=2.26.0

piece() {
  local name=$1
  shift
  rm -rf "ftp/BachJS/zz-$name"
  mkdir -p "ftp/BachJS/zz-$name"
  while (($#)); do
    printf '%b' "$2" >"ftp/BachJS/zz-$name/$1"
    shift 2
  done
}

run() {
  local name=$1 rc
  set +e
  build-aux/engrave-piece.sh "BachJS/zz-$name" "$out/dist/$name" "$out/meta/$name.scm" "$out/logs/$name.log" "$out/ly/$name" >"$out/logs/$name.stdout" 2>&1
  rc=$?
  set -e
  printf '%-14s exit=%s status=%s lily=%s | %s\n' "$name" "$rc" \
    "$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$out/meta/$name.scm" 2>/dev/null || echo none)" \
    "$(grep --count -E 'Processing|Parsing|warning|error' "$out/logs/$name.log" 2>/dev/null)" \
    "$(tr '\n' '|' <"$out/logs/$name.log" 2>/dev/null | cut -c1-200)"
}
mkdir -p "$out/logs" "$out/meta"

V='\\version "2.26.0"\n'
M='{ c'"'"'1 }\n'
# Unknown key, piece sets composer
piece setcomp a.ly "$V"'\\header { composer = "X" mutopiacomposer = "Bogus" }\n'"$M"
# Unknown key, name from the catalog
piece nocomp a.ly "$V"'\\header { mutopiacomposer = "Bogus" }\n'"$M"
# Second assignment on one line, after white space
piece second a.ly "$V"'\\header { composer = "X"\n mutopiacomposer = "BachJS" mutopiacomposer = "Bogus" }\n'"$M"
# After a block comment on the same line
piece aftblock a.ly "$V"'\\header { composer = "X"\n%{ c %} mutopiacomposer = "Bogus" }\n'"$M"
# #"KEY", unknown
piece hashunk a.ly "$V"'\\header { composer = "X"\n mutopiacomposer = #"Bogus" }\n'"$M"
# #"KEY", known, sets composer
piece hashknown a.ly "$V"'\\header { composer = "X"\n mutopiacomposer = #"BachJS" }\n'"$M"
# #"KEY", known, sets no composer
piece hashnocomp a.ly "$V"'\\header { mutopiacomposer = #"BachJS" }\n'"$M"
# The same with a second file that has the line form
piece hashpair a.ly "$V"'\\include "h.ily"\n\\header { mutopiacomposer = #"BachJS" }\n'"$M" h.ily '\\header {\n  mutopiacomposer = "BachJS"\n}\n'
# Unknown key in a line comment, a multi-line block comment
piece comments a.ly "$V"'\\header { composer = "X"\n% mutopiacomposer = "Bogus"\n%{\n mutopiacomposer = "Bogus"\n%}\n mutopiacomposer = "BachJS" }\n'"$M"
# % in a string hides the rest (named limit)
piece pct a.ly "$V"'\\header { composer = "X"\n subtitle = "100%" mutopiacomposer = "Bogus" }\n'"$M"
# Glued after a closing quote (named limit)
piece glued a.ly "$V"'\\header { composer = "X"\n mutopiacomposer = "BachJS"mutopiacomposer = "Bogus" }\n'"$M"
# Value on the next line, sets composer (named limit) and not
piece nextline a.ly "$V"'\\header { composer = "X"\n mutopiacomposer =\n "Bogus" }\n'"$M"
piece nextnocomp a.ly "$V"'\\header { mutopiacomposer =\n "Bogus" }\n'"$M"
# Space in file name, tabs
piece spaces 'my file.ly' "$V"'\\header {\tcomposer = "X"\n\tmutopiacomposer\t=\t"Bogus" }\n'"$M"
# Unknown key in an .ily that no score includes
piece stray a.ly "$V"'\\header { composer = "X" mutopiacomposer = "BachJS" }\n'"$M" b.ily '\\header { mutopiacomposer = "Bogus" }\n'
# Braced, no spaces
piece brace a.ly "$V"'\\header{composer = "X"}\\header{mutopiacomposer="Bogus"}\n'"$M"
# Known key only
piece known a.ly "$V"'\\header { mutopiacomposer = "BachJS" }\n'"$M"

for n in setcomp nocomp second aftblock hashunk hashknown hashnocomp hashpair comments pct glued nextline nextnocomp spaces stray brace known; do
  run "$n"
done
echo "== hashpair published sources"
unzip -p "$out/dist/hashpair/zz-hashpair-lys.zip" 2>/dev/null || ls "$out/dist/hashpair" || true

# Guile cannot read the catalog
cp catalog/composers.scm "$out/composers.scm.orig"
printf '(\n' >>catalog/composers.scm
piece guilefail a.ly "$V"'\\header { mutopiacomposer = "BachJS" }\n'"$M"
run guilefail
echo "meta after guile failure: $(ls "$out/meta/guilefail.scm" 2>&1)"
cp "$out/composers.scm.orig" catalog/composers.scm
cat "$out/logs/guilefail.stdout"
