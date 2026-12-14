#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Engravings of AbtF/Vocalise1 of the Mutopia Project that separate the
# environment, the options of build-aux/engrave-piece.sh, and the sandbox of
# nix build.  Run from the root of the sandbox, with the project in mutopia/.
set -o nounset -o pipefail
root=$PWD
out=$root/out
mkdir -p "$out" work
cp mutopia/ftp/AbtF/Vocalise1/Vocalise1.ly work/
fields=(title subtitle composer opus poet lyricist instrument style source
  license licence copyright date metre meter arranger maintainer
  maintainerEmail maintainerWeb moreInfo lastupdated footer)
headers=()
for field in "${fields[@]}"; do headers+=(--header="$field"); done
common=(--loglevel=WARNING -dno-point-and-click -dpaper-size=a4 -dpreview)
run() {
  local name=$1 rc=0
  shift
  mkdir -p "$out/$name"
  "$@" >"$out/$name/log" 2>&1 || rc=$?
  printf '%s: exit %s\n' "$name" "$rc" >>"$out/summary.txt"
  printf '=== %s: exit %s\n' "$name" "$rc"
  grep --invert-match 'no glyph' "$out/$name/log" | tail -n 8
}
shell() { nix develop ./mutopia --command "$@"; }
devpath=$(shell bash -c 'printf %s "$PATH"')
shell convert-ly --loglevel=WARN --edit work/Vocalise1.ly
cd work || exit 1
run headers shell lilypond "${common[@]}" "${headers[@]}" -o "$out/headers/v" Vocalise1.ly
run copyright shell lilypond "${common[@]}" --header=copyright -o "$out/copyright/v" Vocalise1.ly
run c-locale env -i PATH="$devpath" HOME="$root/home-c" lilypond "${common[@]}" -o "$out/c-locale/v" Vocalise1.ly
run c-locale-headers env -i PATH="$devpath" HOME="$root/home-c" lilypond "${common[@]}" "${headers[@]}" -o "$out/c-locale-headers/v" Vocalise1.ly
cd "$root/mutopia" || exit 1
run make-shell shell make pieces PIECES_UNDER=AbtF/Vocalise1 BUILD="$out/make-shell/build" DIST="$out/make-shell/dist"
cp "$out/make-shell/build/logs/AbtF/Vocalise1.log" "$out/make-shell/piece.log" 2>/dev/null
cd "$root" || exit 1
nix config show sandbox | sed 's/^/sandbox: /' >>"$out/summary.txt"
system=$(nix eval --impure --raw --expr builtins.currentSystem)
run nix-build nix build --print-build-logs --out-link result --impure --expr "(((builtins.getFlake (toString ./mutopia)).packages.$system.default.override { pieces = [ \"AbtF/Vocalise1\" ]; }).overrideAttrs (o: { doCheck = false; postInstall = \"cp -r build/logs \$out/logs\n\"; }))"
cp result/logs/AbtF/Vocalise1.log "$out/nix-build/piece.log" 2>/dev/null
for log in "$out"/*/piece.log; do
  printf '=== %s\n' "$log"
  grep --invert-match 'no glyph' "$log" | head -n 12
done
cat "$out/summary.txt"
