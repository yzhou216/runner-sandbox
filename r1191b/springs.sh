#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: springs.sh REPO OUT VARIANT...
# Counts the "insane spring" programming errors of the LWV22 score on A4:
# for the head with each section of main.ly alone (OUT/sections.tsv), and
# for each VARIANT on the whole score (OUT/variants.tsv).
set -o errexit -o nounset -o pipefail
repo=$1 out=$2
shift 2
mkdir --parents "$out"
out=$(cd "$out" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
lys=ftp/LullyJB/LWV22/LWV22LesPlaisirsDeLIleEnchantee/LWV22LesPlaisirsDeLIleEnchantee-lys
dir=Lully/Fete/LWV22LesPlaisirsDeLIleEnchantee
lily=$(cd "$repo" && nix develop --command bash -c 'command -v lilypond')
run() { # NAME FILE
  (cd "$repo/$lys" && "$lily" --loglevel=WARNING --define-default=no-point-and-click \
    --define-default=paper-size=a4 --output="$out/pdf/$1" "$2" </dev/null) >"$out/logs/$1.log" 2>&1 || true
  printf '%s\t%s\n' "$1" "$(grep --count 'insane spring' "$out/logs/$1.log" || true)"
}
mkdir --parents "$out/logs" "$out/pdf"
git -C "$repo" reset --quiet --hard HEAD
mapfile -t sections < <(grep --only-matching --extended-regexp "^\\\\include \"$dir/[A-Z][^\"]*\\.ily\"" "$repo/$lys/$dir/main.ly" | sed 's/.*\///; s/\.ily"$//')
printf '%s\n' "${sections[@]}" >"$out/section-list.txt"
for s in "${sections[@]}"; do
  sed --regexp-extended "s|^(\\\\include \"$dir/[A-Z][^\"]*\\.ily\")|% \\1|; s|^% (\\\\include \"$dir/$s\\.ily\")|\\1|" \
    "$repo/$lys/$dir/main.ly" >"$repo/$lys/$dir/main-only.ly"
  printf '\\version "2.26.0"\n\\include "header.ly"\n\\include "%s/main-only.ly"\n' "$dir" >"$repo/$lys/only.ly"
  run "only-$s" only.ly >>"$out/sections.tsv"
done
rm --force "$repo/$lys/only.ly" "$repo/$lys/$dir/main-only.ly"
for v in head "$@"; do
  git -C "$repo" reset --quiet --hard HEAD
  python3 "$here/variant.py" "$v" "$repo" >"$out/logs/$v.variant.txt" 2>&1 || { echo "variant $v failed"; cat "$out/logs/$v.variant.txt"; continue; }
  run "$v" LWV22LesPlaisirsDeLIleEnchantee.ly >>"$out/variants.tsv"
done
git -C "$repo" reset --quiet --hard HEAD
rm --recursive --force "${out:?}/pdf"
cat "$out/sections.tsv" "$out/variants.tsv"
