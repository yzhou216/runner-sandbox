#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Debug builds: probes inside c-blosc2, vlang and virtnbdbackup builds.
set -uo pipefail
mkdir -p nixpkgs results
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
nix config show sandbox
b() {
  nix-build --no-out-link -L --timeout 3000 -E "let p = import ./nixpkgs {}; in $1" 2>&1 | tail -n 150
}
echo "=== c-blosc2"
b 'p.c-blosc2.overrideAttrs (o: { sandboxProbe = "dbg1"; postCheck = "cd tests; bad=0; for i in $(seq 1 300); do ./gen_plugins_corpus /tmp >/dev/null 2>&1 || { bad=$((bad+1)); echo \"run $i rc=$?\"; }; done; echo \"bad=$bad\""; })'
echo "=== vlang"
b 'p.vlang.overrideAttrs (o: { sandboxProbe = "dbg1"; preInstall = "echo PKGPATH=$PKG_CONFIG_PATH; which pkg-config; pkg-config --exists sqlite3 && echo pkgconfig-found; ls -la /usr/lib/pkgconfig /usr/local/lib/pkgconfig /opt/homebrew/lib/pkgconfig 2>&1 | head -20; env | grep -i pkg; mkdir -p t; HOME=$TMPDIR ./v -showcc -cg -o t/x cmd/tools/vsqlite.v 2>&1 | tail -30;  exit 1"; })'
echo "=== virtnbdbackup"
b 'p.virtnbdbackup.overrideAttrs (o: { sandboxProbe = "dbg1"; preInstallCheck = "export DYLD_PRINT_LIBRARIES=1; $out/bin/virtnbdbackup -V 2>&1 | grep -aE \"usr/lib|libssl|libcrypto|Auto|version|[0-9]\\.[0-9]\" | head -60; unset DYLD_PRINT_LIBRARIES"; })'
