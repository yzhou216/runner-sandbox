#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# End-to-end cases of the mutopiacomposer check, run in the project
# checkout inside nix develop
set -o nounset -o pipefail
export LILYPOND_VERSION
LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
echo "LilyPond $LILYPOND_VERSION"
res=$PWD/e2e-results
mkdir -p "$res"
mk() { # piece file content
  mkdir -p "ftp/ZzTest/$1/$(dirname -- "$2")"
  printf '%b' "$3" >"ftp/ZzTest/$1/$2"
}
V='\\version "2.26.0"\n'
mk compunk compunk.ly "$V\\\\header { composer = \"C\"\n  mutopiacomposer = \"NoSuch\" }\n{ c1 }\n"
mk catunk catunk.ly "$V\\\\header { mutopiacomposer = \"NoSuch\" }\n{ c1 }\n"
mk hashknown hashknown.ly "$V\\\\header { composer = \"C\"\n  mutopiacomposer = #\"BachJS\" }\n{ c1 }\n"
mk hashnocomp hashnocomp.ly "$V\\\\header {\n  mutopiacomposer = #\"BachJS\" }\n{ c1 }\n"
mk comments comments.ly "$V% mutopiacomposer = \"NoSuch\"\n%{\n  mutopiacomposer = \"NoSuch2\"\n%}\n\\\\header {\n  mutopiacomposer = \"BachJS\" % mutopiacomposer = \"NoSuch3\"\n}\n{ c1 }\n"
mk nested nested-lys/nested.ly "$V\\\\include \"inc/head.ily\"\n{ c1 }\n"
mk nested nested-lys/inc/head.ily "\\\\header { composer = \"C\"\n  mutopiacomposer = \"NestedNoSuch\" }\n"
mk crlfunk crlfunk.ly "$V\r\n\\\\header {\r\n  composer = \"C\"\r\n  mutopiacomposer = \"CrlfNoSuch\"\r\n}\r\n{ c1 }\r\n"
mk crlfknown crlfknown.ly "$V\r\n\\\\header {\r\n  mutopiacomposer = \"BachJS\"\r\n}\r\n{ c1 }\r\n"
mk empty empty.ly "$V\\\\header { composer = \"C\"\n  mutopiacomposer = \"\" }\n{ c1 }\n"
mk known known.ly "$V\\\\header {\n  mutopiacomposer = \"BachJS\"\n}\n{ c1 }\n"
mk glued glued.ly "$V\\\\header { composer = \"C\" title = \"T\"mutopiacomposer = \"GluedNoSuch\" }\n{ c1 }\n"
mk scheme scheme.ly "$V#(define x 1) ; mutopiacomposer = \"SchemeNoSuch\"\n\\\\header { composer = \"C\" mutopiacomposer = \"BachJS\" }\n{ c1 }\n"
for p in compunk catunk hashknown hashnocomp comments nested crlfunk crlfknown empty known glued scheme; do
  build-aux/engrave-piece.sh "ZzTest/$p" "$res/out/$p" "$res/meta/$p.scm" "$res/logs/$p.log" "$res/ly/$p"
  rc=$?
  st=$(grep -o '(status . [a-z]*)' "$res/meta/$p.scm" 2>/dev/null)
  printf '=== %s rc=%s %s\n' "$p" "$rc" "$st"
  sed 's/^/    /' "$res/logs/$p.log"
done
# Broken and missing catalog
cp catalog/composers.scm "$res/composers.scm.bak"
printf '(composer Broken "x"\n' >>catalog/composers.scm
build-aux/engrave-piece.sh ZzTest/known "$res/out/broken" "$res/meta/broken.scm" "$res/logs/broken.log" "$res/ly/broken" 2>"$res/broken.stderr"
printf '=== broken-catalog rc=%s meta=%s\n' "$?" "$(test -e "$res/meta/broken.scm" && echo yes || echo no)"
tail -3 "$res/broken.stderr"
cp "$res/composers.scm.bak" catalog/composers.scm
mv catalog catalog.away
build-aux/engrave-piece.sh ZzTest/known "$res/out/missing" "$res/meta/missing.scm" "$res/logs/missing.log" "$res/ly/missing" 2>"$res/missing.stderr"
printf '=== missing-catalog rc=%s meta=%s\n' "$?" "$(test -e "$res/meta/missing.scm" && echo yes || echo no)"
tail -3 "$res/missing.stderr"
mv catalog.away catalog
