#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Stamp and rebuild scenario for MutopiaProject PR 1218, run in the root of
# a checkout inside nix develop.  Scratch pieces under ftp/BachJS/zz-*
set -o errexit -o nounset -o pipefail
out=${1:?out dir}
mkdir -p "$out"
P=(zz-plain zz-hash zz-y zz-a zz-b zz-known zz-y-alone)
under=$(printf 'BachJS/%s ' "${P[@]}")
mk() { # dir, header line(s)
  mkdir -p "ftp/BachJS/$1"
  cat >"ftp/BachJS/$1/$1.ly" <<LY
\\version "2.26.0"
\\header {
  title = "Scratch $1"
  composer = "Someone"
$2
}
{ c'4 }
LY
}
mk zz-plain '  mutopiacomposer = "NewKeyP"'
mk zz-hash '  mutopiacomposer = #"NewKeyX"'
mk zz-y '  mutopiacomposer = "BachJS"
  mutopiacomposer %{ c %} = #"NewKeyY"'
mk zz-y-alone '  mutopiacomposer %{ c %} = #"NewKeyY"'
mk zz-a '  %{ mutopiacomposer = " %} mutopiacomposer = "NewKeyA"'
mk zz-b '  title = "mutopiacomposer = " mutopiacomposer = "NewKeyB"'
mk zz-known '  mutopiacomposer = "BachJS"'
state() { # label
  {
    echo "=== $1"
    for p in "${P[@]}"; do
      m=build/meta/BachJS/$p.scm
      printf '%s meta-mtime=%s status=%s stamp-sha=%s\n' "$p" \
        "$(stat -c %.9Y "$m" 2>/dev/null || echo none)" \
        "$(grep -o '(status . [a-z]*)' "$m" 2>/dev/null || echo none)" \
        "$(sha256sum <build/stamps/BachJS/$p.stamp | cut -c1-12)"
      grep '^composer ' build/stamps/BachJS/$p.stamp | sed 's/^/    stamp: /' || true
      sed 's/^/    log: /' build/logs/BachJS/$p.log 2>/dev/null | head -5 || true
    done
  } | tee -a "$out/scenario.txt"
}
run() { # label
  echo "=== make: $1" | tee -a "$out/scenario.txt"
  sleep 2
  make PIECES_UNDER="$under" SOURCE_URL= pieces 2>&1 | tee -a "$out/scenario.txt"
  state "$1"
}
run "1 first build"
run "2 no change"
printf '(composer NewKeyQ "Q. Unrelated")\n' >>catalog/composers.scm
run "3 catalog gains unrelated key NewKeyQ"
for k in NewKeyP NewKeyX NewKeyY NewKeyA NewKeyB; do
  printf '(composer %s "%s Name")\n' "$k" "$k" >>catalog/composers.scm
done
run "4 catalog gains NewKeyP NewKeyX NewKeyY NewKeyA NewKeyB"
run "5 no change again"
# Fresh build of the same tree, for what a rebuild would give
rm -rf build/meta/BachJS/zz-* build/stamps/BachJS/zz-* build/logs/BachJS/zz-*
run "6 fresh build with the keys in the catalog"
