#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# eua: ArtDeToucherLeClavecin with the settings of rehearsalMarkAlignSymbol and tupletNumberFormatFunction of 5afc7161b put back
set -o errexit -o nounset -o pipefail
d=ftp/CouperinF/ArtDeToucherLeClavecin/ArtDeToucherLeClavecin-lys
for p in prelude3.ly:14 prelude6.ly:16; do
  f=$d/${p%:*} n=${p#*:}
  grep -q -F '\override Score.RehearsalMark.X-offset = #0.0' <(sed -n "${n}p" "$f")
  sed -i "$((n - 1))a\\        \\\\set Score.rehearsalMarkAlignSymbol = #'time-signature" "$f"
done
f=$d/prelude4.ly
grep -q -F 'c4.( \tuplet 3/2 { bes,32 a, g, f, e, d, } c,2) |' <(sed -n '127p' "$f")
sed -i '126a\        \\set tupletNumberFormatFunction = ##f' "$f"
for f in prelude3.ly prelude4.ly prelude6.ly; do
  diff -u -- "$SESSION/$d/$f" "$d/$f" || true
  test "$(diff -- "$SESSION/$d/$f" "$d/$f" | grep -c '^[<>]')" = 1
done
