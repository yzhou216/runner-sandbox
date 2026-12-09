#!/bin/sh
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# usage: add-credits.sh <credited-subjects.txt> <trailer>; run as a msg-filter
msg=$(cat)
subject=$(printf '%s\n' "$msg" | head -1)
if grep -qxF -- "$subject" "$1"; then
  printf '%s\n' "$msg" | git interpret-trailers --trailer "$2"
else
  printf '%s\n' "$msg"
fi
