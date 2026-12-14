#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Engravings of AbtF/Vocalise1, converted to LilyPond 2.26, that vary one
# factor each.  Run in the shell of the Mutopia flake, from the root of the
# sandbox, with the unwrapped LilyPond of its nixpkgs at lp-unwrapped.
set -o nounset -o pipefail
root=$PWD
out=$root/out
mkdir -p "$out" work
export HOME=$root/home
cp mutopia/ftp/AbtF/Vocalise1/Vocalise1.ly work/
cd work
convert-ly --loglevel=WARN --edit Vocalise1.ly
sed --expression='s/\\with-url #"[^"]*"//g' Vocalise1.ly >no-url.ly
sed --expression='s/№/No./' Vocalise1.ly >ascii-title.ly
common=(--loglevel=WARNING -dno-point-and-click -dpaper-size=a4)
run() {
  local name=$1 rc=0
  shift
  mkdir -p "$out/$name"
  "$@" >"$out/$name/log" 2>&1 || rc=$?
  printf '%s: exit %s\n' "$name" "$rc" >>"$out/summary.txt"
  printf '=== %s: exit %s\n' "$name" "$rc"
  tail -n 6 "$out/$name/log"
}
run default lilypond "${common[@]}" -dpreview --header=title -o "$out/default/v" Vocalise1.ly
run no-gs-api lilypond "${common[@]}" -dpreview -dno-gs-api -o "$out/no-gs-api/v" Vocalise1.ly
run no-preview lilypond "${common[@]}" -o "$out/no-preview/v" Vocalise1.ly
run no-url lilypond "${common[@]}" -dpreview -o "$out/no-url/v" no-url.ly
run ascii-title lilypond "${common[@]}" -dpreview -o "$out/ascii-title/v" ascii-title.ly
run unwrapped "$root/lp-unwrapped/bin/lilypond" "${common[@]}" -dpreview -o "$out/unwrapped/v" Vocalise1.ly
run debug lilypond --loglevel=DEBUG -dno-point-and-click -dpaper-size=a4 -dpreview -o "$out/debug/v" Vocalise1.ly
cat "$out/summary.txt"
