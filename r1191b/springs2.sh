#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: springs2.sh REPO OUT VARIANT...
# Counts the "insane spring" programming errors of the whole LWV22 score
# on A4 for each VARIANT, into OUT/variants.tsv, and keeps the logs.
set -o errexit -o nounset -o pipefail
repo=$1 out=$2
shift 2
mkdir --parents "$out/logs" "$out/pdf"
out=$(cd "$out" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
lys=ftp/LullyJB/LWV22/LWV22LesPlaisirsDeLIleEnchantee/LWV22LesPlaisirsDeLIleEnchantee-lys
lily=$(cd "$repo" && nix develop --command bash -c 'command -v lilypond')
for v in "$@"; do
  git -C "$repo" reset --quiet --hard HEAD
  python3 "$here/variant.py" "$v" "$repo" >"$out/logs/$v.variant.txt" 2>&1
  (cd "$repo/$lys" && "$lily" --loglevel=WARNING --define-default=no-point-and-click \
    --define-default=paper-size=a4 --output="$out/pdf/$v" LWV22LesPlaisirsDeLIleEnchantee.ly </dev/null) >"$out/logs/$v.log" 2>&1 || true
  printf '%s\t%s\t%s\n' "$v" "$(grep --count 'insane spring' "$out/logs/$v.log" || true)" \
    "$(pdfinfo "$out/pdf/$v.pdf" 2>/dev/null | awk '/^Pages:/ {print $2}')" | tee --append "$out/variants.tsv"
done
rm --recursive --force "$out/pdf"
git -C "$repo" reset --quiet --hard HEAD
