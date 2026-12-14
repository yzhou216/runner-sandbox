#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Engravings of AbtF/Vocalise1 of the Mutopia Project in the C locale, which
# fail on Darwin with the header dumps of build-aux/engrave-piece.sh: one
# header field at a time, and the locales and Guile settings that may avoid
# the failure.  Run from the root of the sandbox, with the project in mutopia/.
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
show='(format (current-error-port) "encoding: ~a~%" (fluid-ref %default-port-encoding))'
run() {
  local name=$1 rc=0
  shift
  mkdir -p "$out/$name"
  "$@" >"$out/$name/log" 2>&1 || rc=$?
  printf '%s: exit %s\n' "$name" "$rc" >>"$out/summary.txt"
  printf '=== %s: exit %s\n' "$name" "$rc"
  grep --invert-match 'no glyph' "$out/$name/log" | tail -n 8
}
shell() { nix develop "$root/mutopia" --command "$@"; }
devpath=$(shell bash -c 'printf %s "$PATH"')
shell convert-ly --loglevel=WARN --edit work/Vocalise1.ly
locale -a | grep --ignore-case --extended-regexp '^(c|posix|en_us)[.]|utf' |
  sed 's/^/locale: /' >>"$out/summary.txt"
clean() { env -i PATH="$devpath" HOME="$root/home" "$@"; }
cd work || exit 1
run c-headers clean lilypond -e "$show" "${common[@]}" "${headers[@]}" -o "$out/c-headers/v" Vocalise1.ly
for field in "${fields[@]}"; do
  run "c-$field" clean lilypond "${common[@]}" --header="$field" -o "$out/c-$field/v" Vocalise1.ly
done
for locale in C.UTF-8 en_US.UTF-8; do
  run "lc-all-$locale" clean LC_ALL="$locale" lilypond -e "$show" "${common[@]}" "${headers[@]}" -o "$out/lc-all-$locale/v" Vocalise1.ly
done
run lc-ctype-UTF-8 clean LC_CTYPE=UTF-8 lilypond -e "$show" "${common[@]}" "${headers[@]}" -o "$out/lc-ctype-UTF-8/v" Vocalise1.ly
run guile-utf8 clean lilypond -e '(fluid-set! %default-port-encoding "UTF-8")' "${common[@]}" "${headers[@]}" -o "$out/guile-utf8/v" Vocalise1.ly
cat "$out/summary.txt"
