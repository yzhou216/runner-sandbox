#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares the screenshots of the passes in DIRECTORY, whose subdirectories are
# named VERSION-PASS, step by step with ImageMagick, and writes a table of the
# count of differing pixels for each pair, with an image of each difference
# into DIRECTORY/diff
#
# Usage: compare.sh DIRECTORY, with compare from ImageMagick on PATH
set -uo pipefail

dir=$(readlink -f "$1")
mkdir -p "$dir/diff"
pairs="old-1:old-2 mid-1:mid-2 new-1:new-2 old-1:mid-1 mid-1:new-1 old-1:new-1 old-2:new-2"
{
  printf 'step'
  for pair in $pairs; do printf ' %s' "$pair"; done
  printf '\n'
  for shot in "$dir"/old-1/[0-9]*.png; do
    step=$(basename "$shot" .png)
    printf '%s' "$step"
    for pair in $pairs; do
      a=${pair%%:*}
      b=${pair##*:}
      if [ -f "$dir/$a/$step.png" ] && [ -f "$dir/$b/$step.png" ]; then
        count=$(compare -metric AE "$dir/$a/$step.png" "$dir/$b/$step.png" "$dir/diff/$step.$a.$b.png" 2>&1 | awk '{print $1}')
        [ "$count" = 0 ] && rm -f "$dir/diff/$step.$a.$b.png"
      else
        count=missing
      fi
      printf ' %s' "$count"
    done
    printf '\n'
  done
} | column -t | tee "$dir/table.txt"
