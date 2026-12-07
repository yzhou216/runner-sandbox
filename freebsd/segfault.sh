#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Run in the FreeBSD virtual machine by segfault-vm.sh: the CPU features the
# guest sees, then four minutes of build.sh's nix-build and a nix copy of the
# store, with a backtrace of every core dump.  On the Intel Xeon 6975P-C
# runners both segfaulted within a minute, even with AVX-512 hidden (run
# 47767435652).
set -uo pipefail

dmesg | grep -E 'CPU:|Features|XSAVE' | sort -u

mkdir -p /tmp/cores
sysctl kern.corefile=/tmp/cores/%N.%P.core > /dev/null
ulimit -c unlimited

export NIX_CONF_DIR=/usr/local/etc/nix
mkdir -p "$NIX_CONF_DIR"
cat > "$NIX_CONF_DIR/nix.conf" <<EOF
build-users-group =
sandbox = false
experimental-features = nix-command
substituters = https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
ssl-cert-file = /usr/local/share/certs/ca-root-nss.crt
max-jobs = 2
cores = 4
EOF

timeout -k 10 120 fetch -q -o /tmp/nixpkgs.tar.gz "https://github.com/yzhou216/nixpkgs/archive/$REV.tar.gz" || exit 1
mkdir /tmp/nixpkgs
tar -xzf /tmp/nixpkgs.tar.gz -C /tmp/nixpkgs --strip-components 1 || exit 1
cd /tmp/nixpkgs
export NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1

args=()
for attr in $ATTRS; do args+=(-A "$attr"); done

# 124 means still building when the time ran out, as it should be
rc=0
timeout -k 30 240 nix-build -Q --keep-going --no-out-link "${args[@]}" > /tmp/build.log 2>&1 || rc=$?
echo "nix-build: $rc, $(grep -c "^copying path .* from 'https://cache.nixos.org'" /tmp/build.log) substitutions and $(grep -c '^building ' /tmp/build.log) builds started"

rc=0
timeout -k 30 300 nix copy --all --to "file:///tmp/cache?compression=zstd" > /tmp/copy.log 2>&1 || rc=$?
echo "nix copy: $rc, $(find /tmp/cache -name '*.narinfo' 2> /dev/null | wc -l) paths copied"

for core in /tmp/cores/*.core; do
  [ -e "$core" ] || continue
  echo "-- $core"
  case $(basename "$core") in
    nix*) target=(/usr/local/bin/nix) ;;
    *) target=() ;;
  esac
  timeout -k 10 120 lldb --batch "${target[@]}" -c "$core" \
    -o 'thread backtrace' -o 'disassemble --pc --count 4' 2>&1 | grep -vE '^\(lldb\)|^Core file' | head -40
done
