#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# zd1: vanduyse1 without the RemoveEmptyVerticalGroup override at line 601
set -o errexit -o nounset -o pipefail
f=ftp/DuyseFv/vanduyse1/vanduyse1.ly
grep -q -P -- '^\s*\\override RemoveEmptyVerticalGroup #.remove-first = ##f$' <(sed -n '601p' "$f")
sed -i '601d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
