#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# zd6: vanduyse6 without the RemoveEmptyVerticalGroup override at line 886
set -o errexit -o nounset -o pipefail
f=ftp/DuyseFv/vanduyse6/vanduyse6.ly
grep -q -P -- '^\s*\\override RemoveEmptyVerticalGroup #.remove-first = ##f$' <(sed -n '886p' "$f")
sed -i '886d' "$f"
diff -u -- "$SESSION/$f" "$f" || true
test "$(diff -- "$SESSION/$f" "$f" | grep -c '^[<>]')" = 1
