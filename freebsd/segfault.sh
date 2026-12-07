#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Why nix-build and nix copy segfaulted in run 47748692059 but not in run
# 47732932351: the CPU the virtual machine sees, then the first minutes of
# build.sh's work four times, alternately with and without ssl-cert-file, each
# from an empty store, with a backtrace of every core dump.
set -uo pipefail

sysctl hw.model hw.ncpu
grep -E 'Features|XSAVE' /var/run/dmesg.boot || true
sysctl -a | grep -i xsave || true
command -v lldb || true

mkdir -p /tmp/cores
sysctl kern.corefile=/tmp/cores/%N.%P.core
ulimit -c unlimited

export NIX_CONF_DIR=/usr/local/etc/nix
mkdir -p "$NIX_CONF_DIR"
fetch -q -o /tmp/nixpkgs.tar.gz "https://github.com/yzhou216/nixpkgs/archive/$REV.tar.gz"
mkdir /tmp/nixpkgs
tar -xzf /tmp/nixpkgs.tar.gz -C /tmp/nixpkgs --strip-components 1
cd /tmp/nixpkgs
export NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1

args=()
for attr in $ATTRS; do args+=(-A "$attr"); done

for variant in cafile plain cafile2 plain2; do
  {
    echo 'build-users-group ='
    echo 'sandbox = false'
    echo 'experimental-features = nix-command'
    echo 'substituters = https://cache.nixos.org'
    echo 'trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY='
    echo 'max-jobs = 2'
    echo 'cores = 4'
    case $variant in
      cafile*) echo 'ssl-cert-file = /usr/local/share/certs/ca-root-nss.crt' ;;
    esac
  } > "$NIX_CONF_DIR/nix.conf"

  rc=0
  timeout 180 nix-build -Q --keep-going --no-out-link "${args[@]}" > "/tmp/$variant.log" 2>&1 || rc=$?
  echo "$variant: nix-build exited with $rc, $(grep -c "^copying path .* from 'https://cache.nixos.org'" "/tmp/$variant.log") substitutions started"
  grep -E 'unable to download|Segmentation|signal' "/tmp/$variant.log" | head -5

  rc=0
  nix copy --all --to "file:///tmp/cache-$variant?compression=zstd" > "/tmp/copy-$variant.log" 2>&1 || rc=$?
  echo "$variant: nix copy exited with $rc, $(find "/tmp/cache-$variant" -name '*.narinfo' 2> /dev/null | wc -l) paths copied"
  rm -rf "/tmp/cache-$variant"

  nix-collect-garbage > /dev/null 2>&1 || echo "$variant: nix-collect-garbage failed"
done

for core in /tmp/cores/*.core; do
  [ -e "$core" ] || continue
  echo "== $core"
  case $(basename "$core") in
    nix*) target=(/usr/local/bin/nix) ;;
    *) target=() ;;
  esac
  lldb --batch "${target[@]}" -c "$core" \
    -o 'thread backtrace all' -o 'disassemble --pc --count 6' -o 'register read' 2>&1 | head -200
done
