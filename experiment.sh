#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Engravings of AbtF/Vocalise1 of the Mutopia Project with the dump of the
# copyright header field, which fail on Darwin in a clean environment and pass
# in the shell of nix develop.  The script removes the variables of the shell
# one group at a time and keeps only those the engraving needs to pass.  Run
# from the root of the sandbox, with the project in mutopia/.
set -o nounset -o pipefail
root=$PWD
out=$root/out
mkdir -p "$out" work
cp mutopia/ftp/AbtF/Vocalise1/Vocalise1.ly work/
common=(--loglevel=WARNING -dno-point-and-click -dpaper-size=a4 -dpreview --header=copyright)
shell() { nix develop "$root/mutopia" --command "$@"; }
devpath=$(shell bash -c 'printf %s "$PATH"')
shell convert-ly --loglevel=WARN --edit work/Vocalise1.ly
shell env -0 >"$out/devenv"
vars=()
while IFS= read -r -d '' var; do
  case $var in PATH=* | BASH_FUNC_*) ;; *) vars+=("$var") ;; esac
done <"$out/devenv"
tr '\0' '\n' <"$out/devenv" | cut --characters=1-200 | sort >"$out/devenv.txt"
cd work || exit 1
count=0
passes() {
  count=$((count + 1))
  rm -rf "$root/try"
  mkdir -p "$root/try"
  env -i PATH="$devpath" "$@" lilypond "${common[@]}" -o "$root/try/v" Vocalise1.ly >"$root/try/log" 2>&1
}
run() {
  local name=$1 rc=0
  shift
  mkdir -p "$out/$name"
  "$@" >"$out/$name/log" 2>&1 || rc=$?
  printf '%s: exit %s\n' "$name" "$rc" >>"$out/summary.txt"
  printf '=== %s: exit %s\n' "$name" "$rc"
  grep --invert-match 'no glyph' "$out/$name/log" | tail -n 8
}
run dev-shell-debug shell lilypond "${common[@]}" --loglevel=DEBUG -o "$out/dev-shell-debug/v" Vocalise1.ly
run clean-debug env -i PATH="$devpath" lilypond "${common[@]}" --loglevel=DEBUG -o "$out/clean-debug/v" Vocalise1.ly
if passes; then
  echo 'clean: passes' >>"$out/summary.txt"
elif ! passes "${vars[@]}"; then
  echo 'clean with every variable of the shell: fails' >>"$out/summary.txt"
  cp "$root/try/log" "$out/all-vars.log"
else
  keep=("${vars[@]}")
  for size in 16 4 1; do
    i=0
    while ((i < ${#keep[@]})); do
      trial=("${keep[@]:0:i}" "${keep[@]:i+size}")
      if passes "${trial[@]}"; then keep=("${trial[@]}"); else i=$((i + size)); fi
    done
  done
  printf 'needed after %s engravings:\n' "$count" >>"$out/summary.txt"
  printf '  %s\n' "${keep[@]}" | cut --characters=1-300 >>"$out/summary.txt"
  for var in "${keep[@]}"; do
    name=${var%%=*}
    run "only-$name" env -i PATH="$devpath" "$var" lilypond "${common[@]}" -o "$out/only-$name/v" Vocalise1.ly
  done
fi
cat "$out/summary.txt"
