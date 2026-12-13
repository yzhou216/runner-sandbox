#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Finds which file dumpcap -D needs outside the store: it crashes in
# CFNumberFormatterCreateNumberFromString under the Nix sandbox
set -uo pipefail
mkdir -p nixpkgs
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
cli=$(nix-build --no-out-link ./nixpkgs -A wireshark-cli)
dc=$cli/bin/dumpcap

echo "=== fs_usage of an unsandboxed run"
sudo fs_usage -w -f filesys dumpcap >fs.log 2>&1 &
sleep 3
"$dc" -D >/dev/null
sleep 2
sudo pkill fs_usage
command grep -a -o ' /[^ ]*' fs.log | command grep -a -v '^ /nix/store' | sort | uniq -c | sort -rn | head -80

echo "=== sandbox trace"
rm -f /tmp/dc.sb
sandbox-exec -p '(version 1)(trace "/tmp/dc.sb")' "$dc" -D 2>&1 | tail -3
echo "rc=${PIPESTATUS[0]}"
command grep -a -v '/nix/store' /tmp/dc.sb | head -100

echo "=== bisect"
try() {
  echo "--- $1"
  sandbox-exec -p "(version 1)(allow default)$2" "$dc" -D 2>&1 | tail -2
  echo "rc=${PIPESTATUS[0]}"
}
try icu '(deny file-read* (subpath "/usr/share/icu"))'
try usr-share '(deny file-read* (subpath "/usr/share"))'
try library '(deny file-read* (subpath "/Library"))'
try private-var '(deny file-read* (subpath "/private/var"))'
try private-etc '(deny file-read* (subpath "/private/etc"))'
try users '(deny file-read* (subpath "/Users"))'
try system-library '(deny file-read* (subpath "/System/Library") (with no-report))'
try all-reads-outside-store-and-usr-lib '(deny file-read* (require-not (require-any (subpath "/nix/store") (subpath "/usr/lib") (subpath "/dev") (literal "/"))))'
