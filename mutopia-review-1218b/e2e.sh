#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: e2e.sh OUT  (in a checkout of MutopiaProject, inside nix develop)
#
# Engraves scratch pieces under ftp/ZTest with make and records the status
# and the log of each, then tests the stamp of a #"KEY" piece when the
# catalog gains its key, with list-pieces.sh of the head and of master,
# and a catalog that Guile cannot read.
set -o nounset -o pipefail
out=$(realpath "$1")
mkdir -p "$out"
V='\\version "2.26.0"\n'
M='{ c'"'"'1 }\n'
mk() { mkdir -p "ftp/$1"; printf '%b' "$3" >"ftp/$1/$2"; }
report() {
  for m in build/meta/ZTest/*.scm build/meta/ZTest/*/*.scm; do
    [[ -f $m ]] || continue
    p=${m#build/meta/}
    p=${p%.scm}
    printf '== %s: %s\n' "$p" "$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$m")"
    grep --invert-match 'warning: \(cannot find\|no.*font\)' "build/logs/$p.log" | head -n 8
  done
}
H='\\header { title = "T" '
mk ZTest/a a.ly "$V$H composer = \"X\" mutopiacomposer = \"NoSuchA\" }\n$M"
mk ZTest/b b.ly "$V$H\n  % mutopiacomposer = \"NoSuchB1\"\n  %{ mutopiacomposer = \"NoSuchB2\"\n  %} mutopiacomposer = \"BachJS\"\n}\n$M"
mk "ZTest/c/c-lys/sub dir" "h h.ily" "$H mutopiacomposer = \"NoSuchC\" }\n"
mk ZTest/c/c-lys c.ly "$V\\include \"sub dir/h h.ily\"\n$M"
mkdir -p zshared
printf '%b' "$H composer = \"X\" mutopiacomposer = \"NoSuchD\" }\n" >zshared/h.ily
mkdir -p ftp/ZTest/d
ln -s ../../../zshared/h.ily ftp/ZTest/d/h.ily
mk ZTest/d d.ly "$V\\include \"h.ily\"\n$M"
mk ZTest/e e.ly "$V$H mutopiacomposer = #\"BachJS\" }\n$M"
mk ZTest/f f.ly "$V$H composer = \"X\"\n  mutopiacomposer = #\"ZzNew\" }\n$M"
mk ZTest/g g.ly "$V$H composer = \"X\"\r\n  mutopiacomposer = \"NoSuchG\" }\r\n$M"
mk ZTest/h h.ly "$V$H subtitle = \"100%\" mutopiacomposer = \"NoSuchH\" }\n$M"
mk ZTest/k k.ly "$V$H mutopiacomposer = \"BachJS\" }\n$M"
mk ZTest/l l.ly "$V$H composer = \"X\" mutopiacomposer = \"\" }\n$M"

run() {
  printf '### %s\n' "$1"
  make --keep-going PIECES_UNDER="${2:-ZTest}" pieces >"$out/$1.make" 2>&1
  printf 'make exit %d\n' "$?"
  grep --extended-regexp 'engraved|FAILED|Error|error' "$out/$1.make" | grep --invert-match 'warning' | head -n 30
  report
}
run 1-first
# Catalog gains ZzNew, at the end of the file
cp catalog/composers.scm "$out/composers.scm.orig"
printf '(composer ZzNew "Z. New" #:born 1900 #:died 1950)\n' >>catalog/composers.scm
run 2-key-added
# Control: list-pieces.sh of master, without #"KEY" in the stamp
cp "$out/composers.scm.orig" catalog/composers.scm
rm -rf build dist
git show HEAD~4:build-aux/list-pieces.sh >build-aux/list-pieces.sh
run 3-master-list-first ZTest/f
printf '(composer ZzNew "Z. New" #:born 1900 #:died 1950)\n' >>catalog/composers.scm
run 4-master-list-key-added ZTest/f
git checkout build-aux/list-pieces.sh
cp "$out/composers.scm.orig" catalog/composers.scm
# Catalog that Guile cannot read, for a new piece
printf '(composer Broken\n' >>catalog/composers.scm
mk ZTest/m m.ly "$V$H mutopiacomposer = \"BachJS\" }\n$M"
run 5-broken-catalog ZTest/m
tail -n 20 "$out/5-broken-catalog.make"
ls -l build/meta/ZTest/ build/logs/ZTest/ 2>&1 | head -n 40
cp "$out/composers.scm.orig" catalog/composers.scm
exit 0
