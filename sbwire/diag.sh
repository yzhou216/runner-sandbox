#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs dumpcap -D under a profile close to the Nix sandbox's, adding one
# permission at a time, and prints the crash report of the failing run
set -uo pipefail
mkdir -p nixpkgs
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
cli=$(nix-build --no-out-link ./nixpkgs -A wireshark-cli)
dc=$cli/bin/dumpcap
base='(version 1)(deny default)(allow process-fork process-exec file-read* sysctl-read ipc-posix* ipc-sysv* system-socket)(allow signal (target same-sandbox))(allow mach-lookup (global-name "com.apple.system.opendirectoryd.libinfo"))(allow file-write* (literal "/dev/null"))'
reports=$HOME/Library/Logs/DiagnosticReports
try() {
  echo "=== $1"
  rm -f "$reports"/dumpcap*
  sandbox-exec -p "$base$2" "$dc" -D 2>&1 | tail -4
  echo "rc=${PIPESTATUS[0]}"
  sleep 4
  for r in "$reports"/dumpcap*; do
    [ -f "$r" ] || continue
    echo "--- crash report $r"
    command grep -o '"symbol":"[^"]*"\|"exception":{[^}]*}\|"termination":{[^}]*}' "$r" | head -40
  done
}
try base ''
try +network '(allow network*)'
try +mach-all '(allow mach-lookup)'
try +iokit '(allow iokit-open)'
try +ioctl '(allow file-ioctl)'
try +network+mach-all '(allow network*)(allow mach-lookup)'
try +everything '(allow network*)(allow mach-lookup)(allow iokit-open)(allow file-ioctl)(allow file-write*)'
try +configd '(allow mach-lookup (global-name-prefix "com.apple.SystemConfiguration"))'
try +userdefaults '(allow mach-lookup (global-name "com.apple.cfprefsd.daemon")(global-name "com.apple.cfprefsd.agent"))'
