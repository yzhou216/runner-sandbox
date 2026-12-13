#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Lists the libraries loaded by "import libvirt" outside the sandbox
set -x
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" | tar -xz --strip-components=1 -C nixpkgs 2>/dev/null || { mkdir -p nixpkgs; curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" | tar -xz --strip-components=1 -C nixpkgs; }
py=$(nix-build --no-out-link -E 'with import ./nixpkgs {}; python3.withPackages (ps: [ ps.libvirt ])')
curl_=$(nix-build --no-out-link -E 'with import ./nixpkgs {}; curl')
otool -L "$curl_"/lib/libcurl.4.dylib
for l in $(otool -L "$curl_"/lib/libcurl.4.dylib | awk '/nix\/store/{print $1}'); do echo "== $l"; otool -L "$l"; done
DYLD_PRINT_LIBRARIES=1 "$py/bin/python3" -c 'import libvirt; print("ok")' 2>&1 | command grep -a -v "^dyld.*nix/store.*python"
echo "exit $?"
vm_(){ :; }
"$py/bin/python3" -c 'import libvirt' ; echo "exit unsandboxed $?"
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny file-read* (subpath "/private/etc/ssl"))' "$py/bin/python3" -c 'import libvirt; print("ok")'; echo "exit sbx $?"
