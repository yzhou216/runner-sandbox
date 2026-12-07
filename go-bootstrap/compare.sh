#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Compares Go built from source in ./new with Go built from the binary
# bootstrap in ./old, for each attribute given (default go_1_26 go_1_27).
# Content-addressing both rewrites their self-references, so equal
# content-addressed paths mean the outputs differ only in their own store
# paths.
#
# Usage: compare.sh [attribute...]
set -euo pipefail
mkdir -p logs
status=0
[ "$#" -gt 0 ] || set -- go_1_26 go_1_27

for attr; do
  new=$(nix-build ./new -A "$attr" --no-out-link)
  old=$(nix-build ./old -A "$attr" --no-out-link)
  echo "$attr: old $old, new $new"
  diff -r --no-dereference "$old" "$new" > "logs/$attr-diff.txt" || true
  echo "$attr: $(wc -l < "logs/$attr-diff.txt") lines of diff -r"
  head -20 "logs/$attr-diff.txt"
  nix store make-content-addressed --json "$old" "$new" > "logs/$attr-ca.json"
  ca_old=$(jq -r --arg p "$old" '.rewrites[$p]' "logs/$attr-ca.json")
  ca_new=$(jq -r --arg p "$new" '.rewrites[$p]' "logs/$attr-ca.json")
  echo "$attr: content-addressed old $ca_old, new $ca_new"
  if [ "$ca_old" = "$ca_new" ]; then
    echo "$attr: identical apart from the store path"
  else
    echo "$attr: outputs differ"
    status=1
  fi
done

exit "$status"
