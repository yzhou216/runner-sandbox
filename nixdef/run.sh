#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the probe of nixdef/probe.nix and the attributes of nixdef/shard.txt
# from Nixpkgs REV with sandbox = true, under the Nix daemon setup MODE:
#   default  Nix as installed; also runs nixdef/sbx.sh, then tries
#            __impureHostDeps before and after extending
#            allowed-impure-host-deps
#   paths    extra-sandbox-paths = /private/var/db/timezone /usr/share/icu
#   patched  a daemon built from nixComponents_2_36 with nixdef/nix.patch
# The host time zone is set to Asia/Tokyo first, to see whether builds read
# it.  Writes results/<mode>.tsv, probe logs and one log per failure.
set -euo pipefail
mode=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results
mkdir -p "$out" nixpkgs
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs

sudo ln -sfn /var/db/timezone/zoneinfo/Asia/Tokyo /etc/localtime
ls -l /etc/localtime
date +%z

cert=/nix/var/nix/profiles/default/etc/ssl/certs/ca-bundle.crt
restart() {
  sudo launchctl kickstart -k system/org.nixos.nix-daemon
  sleep 5
}

case $mode in
  paths)
    echo "extra-sandbox-paths = /private/var/db/timezone /usr/share/icu" |  echo "allowed-impure-host-deps = /System/Library /usr/lib /dev /bin/sh /private/var/db/timezone /var/db/timezone /usr/share/icu" | sudo tee -a /etc/nix/nix.conf
    restart
    ;;
  patched)
    start=$(date +%s)
    nixdrv=$(sudo /nix/var/nix/profiles/default/bin/nix-build --option sandbox false --no-out-link -E "
      let p = import ./nixpkgs { };
      in (p.nixVersions.nixComponents_2_36.appendPatches [ $here/nix.patch ]).nix-cli")
    echo "patched nix $nixdrv built in $(($(date +%s) - start)) s" | tee "$out/patched-nix.txt"
    { nix-store -qR "$nixdrv" | command grep -a nix-store | xargs -I{} grep -rl --text private/var/db/timezone {} || true; } | tee -a "$out/patched-nix.txt"
    sudo launchctl bootout system/org.nixos.nix-daemon
    sudo env NIX_SSL_CERT_FILE="$cert" OBJC_DISABLE_INITIALIZE_FORK_SAFETY=YES "$nixdrv/bin/nix-daemon" >"$out/daemon.log" 2>&1 &
    sleep 5
    ;;
esac

cat /etc/nix/nix.conf
nix store info
nix config show sandbox
nix config show sandbox-paths
nix config show allowed-impure-host-deps

probe() {
  local log=$out/probe-$mode-$1${2:+-$2}.log
  echo "=== probe $1 ${2:-}"
  if nix-build --no-out-link --arg variant "\"$1\"" "$here/probe.nix" >"$log" 2>&1; then
    echo "probe $1 built"
  else
    echo "probe $1 failed"
  fi
  command grep -a -E '^(access|readlink|TZ|net|dumpcap|java|error|getprotobyname|getservbyname)' "$log" || tail -20 "$log"
}

probe plain
if [ "$mode" = default ]; then
  bash "$here/sbx.sh" "$(nix-build --no-out-link nixpkgs -A python3)" 2>&1 | tee "$out/sbx.log"
  probe impPrivate before
  echo "extra-allowed-impure-host-deps = /private/var/db/timezone /var/db/timezone /usr/share/icu" | sudo tee -a /etc/nix/nix.conf
  restart
  nix config show allowed-impure-host-deps
  probe impPrivate
  probe impVar
fi

mkexpr() {
  cat <<NIX
let p = import ./nixpkgs { };
in p.$1.overrideAttrs { sandboxProbe = "nixdef"; }
NIX
}

[ "${SHARD:-1}" = 1 ] || exit 0
tsv=$out/$mode.tsv
: >"$tsv"
while read -r attr; do
  [ -n "$attr" ] || continue
  start=$(date +%s)
  log=$out/$mode-$attr.log
  if nix-build --no-out-link --keep-going --timeout 3600 -E "$(mkexpr "$attr")" >"$log" 2>&1; then
    status=ok
  else
    status=fail
  fi
  printf '%s\t%s\t%s\n' "$attr" "$status" "$(($(date +%s) - start))" | tee -a "$tsv"
done <"$here/shard.txt"
