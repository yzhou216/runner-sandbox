#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs dumpcap -D under small Seatbelt profiles that each deny one thing the
# Nix sandbox denies, to find which denial makes it crash
set -uo pipefail
mkdir -p nixpkgs
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
cli=$(nix-build --no-out-link ./nixpkgs -A wireshark-cli)
dc=$cli/bin/dumpcap
echo "--- unsandboxed"; "$dc" -D; echo "rc=$?"
try() {
  echo "=== $1"
  sandbox-exec -p "(version 1)(allow default)$2" "$dc" -D 2>&1 | tail -3
  echo "rc=${PIPESTATUS[0]}"
}
try configd '(deny mach-lookup (global-name "com.apple.SystemConfiguration.configd"))'
try scdynamicstore '(deny mach-lookup (global-name-prefix "com.apple.SystemConfiguration"))'
try all-mach '(deny mach-lookup)'
try bpf '(deny file* (regex #"^/dev/bpf"))'
try dev '(deny file-read* file-write* (subpath "/dev"))'
try network '(deny network*)'
try iokit '(deny iokit-open)'
try sysctl '(deny sysctl-read)'
try ioctl '(deny file-ioctl)'
echo "=== lldb under all-mach"
cat >bt.sh <<EOS
sandbox-exec -p '(version 1)(allow default)(deny mach-lookup)' $dc -D
EOS
lldb --batch -o 'settings set target.process.follow-fork-mode child' -o run -o bt -o 'image list' -- /bin/bash bt.sh 2>&1 | tail -60
echo "=== lldb direct all-mach via sandbox-exec target"
lldb --batch -o run -o bt -- /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny mach-lookup)' "$dc" -D 2>&1 | tail -40
