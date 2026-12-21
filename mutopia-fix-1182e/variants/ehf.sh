#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ehf: hwv361 with the two forced-distance overrides of 7dbc7ec6d put back
set -o errexit -o nounset -o pipefail
d=ftp/HandelGF/HWV361/hwv361/hwv361-lys
f=$d/HWV361-piano-4.ly
grep -q -F "\override Staff.Rest #'staff-position = #0" <(sed -n '13p' "$f")
sed -i "13a\\  \\\\override PianoStaff.VerticalAlignment #'forced-distance = #11" "$f"
f=$d/HWV361-piano-layout.ly
grep -q -F '\accepts Dynamics' <(sed -n '32p' "$f")
sed -i "32a\\    \\\\override VerticalAlignment #'forced-distance = #12" "$f"
for f in HWV361-piano-4.ly HWV361-piano-layout.ly; do
  diff -u -- "$SESSION/$d/$f" "$d/$f" || true
  test "$(diff -- "$SESSION/$d/$f" "$d/$f" | grep -c '^[<>]')" = 1
done
