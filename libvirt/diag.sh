#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Prints otool -L of every dylib and shared object under the paths given
for p in "$@"; do
  find "$p/" \( -name '*.dylib' -o -name '*.so' \) | sort | while read -r f; do
    echo "== $f"; otool -L "$f"
  done
done
