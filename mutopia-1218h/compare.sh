#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh ARTIFACTDIR
# Inventories each engraving (every published file, zip members by
# content) and compares consecutive commits of PR 1218.
set -o errexit -o nounset -o pipefail
art=$1
order=(master c1-81ae0a181 c2-41ae3c15d c3-b8cb8e8c6 c4-3e610b4e9)
for d in "$art"/*/; do
  n=$(basename "$d")
  mkdir -p "x/$n"
  tar --extract --file="$d/build.tar" -C "x/$n"
  (cd "x/$n/dist/ftp" && find . -type f | LC_ALL=C sort | while read -r f; do
    case $f in
      *.zip)
        unzip -Z1 "$f" | LC_ALL=C sort | while read -r m; do
          [[ $m == */ ]] && continue
          printf '%s!%s %s\n' "$f" "$m" "$(unzip -p "$f" "$m" | sha256sum | cut -c1-16)"
        done ;;
      *) printf '%s %s\n' "$f" "$(sha256sum <"$f" | cut -c1-16)" ;;
    esac
  done) >"inv-$n.txt"
  (cd "x/$n/build/meta" && find . -name '*.scm' | LC_ALL=C sort | while read -r m; do
    printf '%s %s %s\n' "$m" "$(grep -o '(status . [a-z]*)' "$m")" "$(grep -o '(warnings . [0-9]*)' "$m")"
  done) >"meta-$n.txt"
  echo "=== $n: $(head -1 "$d/rev.txt")"
  sed 1d "$d/rev.txt"
  grep -m1 'GNU LilyPond' "$d/make.log" || true
  cat "meta-$n.txt"
  echo "--- logs"
  (cd "x/$n/build/logs" && find . -name '*.log' | LC_ALL=C sort | while read -r l; do
    printf '%s: %s lines, %s warnings\n' "$l" "$(wc -l <"$l")" "$(grep -c 'warning:' "$l" || true)"
    if grep -q -v 'warning:\|^\s' "$l"; then grep -v 'Processing\|Interpreting\|Preprocessing\|Finding\|Fitting\|Drawing\|Layout\|Converting\|Success\|Parsing\|Solving\|Calculating\|Element\|MIDI output\|Track' "$l" | head -12 | sed 's/^/    /'; fi
  done)
  [[ ! -f $d/guile.log ]] || { echo "--- guile failure"; tail -8 "$d/guile.log"; }
done
for i in 1 2 3 4; do
  a=${order[i-1]} b=${order[i]}
  echo "=== diff $a -> $b (published files, by content)"
  diff "inv-$a.txt" "inv-$b.txt" || true
  echo "--- meta"
  diff "meta-$a.txt" "meta-$b.txt" || true
  echo "--- logs"
  diff -r "x/$a/build/logs" "x/$b/build/logs" || true
  echo "--- published sources"
  for z in $(cd "x/$b/dist/ftp" && find . -name '*-lys.zip' -o -name '*.ly' | LC_ALL=C sort); do
    rm -rf sa sb && mkdir sa sb
    if [[ $z == *.zip ]]; then
      (cd sa && unzip -q "../x/$a/dist/ftp/$z") ; (cd sb && unzip -q "../x/$b/dist/ftp/$z")
    else
      cp "x/$a/dist/ftp/$z" sa/ ; cp "x/$b/dist/ftp/$z" sb/
    fi
    diff -r -u sa sb | sed "s|^|$z: |" || true
  done
done
echo "=== mixed: master ftp with head build-aux; edge: head with scratch pieces"
echo "=== head vs mixed (published files)"
diff inv-c4-3e610b4e9.txt inv-mixed.txt || true
