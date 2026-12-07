#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Run in the FreeBSD virtual machine by segfault-vm.sh: the CPU the guest sees,
# then the first minutes of build.sh's work twice, each from an empty store,
# with a backtrace of every core dump.  Everything has a time limit, since the
# run of 47751205703 on an Intel host hung.
set -uo pipefail

sysctl hw.model hw.ncpu
dmesg | grep -E 'Features|XSAVE' || true

mkdir -p /tmp/cores
sysctl kern.corefile=/tmp/cores/%N.%P.core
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

echo "fetching Nixpkgs"
timeout -k 10 120 fetch -q -o /tmp/nixpkgs.tar.gz "https://github.com/yzhou216/nixpkgs/archive/$REV.tar.gz" || echo "fetch failed"
mkdir /tmp/nixpkgs
timeout -k 10 120 tar -xzf /tmp/nixpkgs.tar.gz -C /tmp/nixpkgs --strip-components 1 || echo "tar failed"
cd /tmp/nixpkgs
export NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1

args=()
for attr in $ATTRS; do args+=(-A "$attr"); done

for attempt in 1 2; do
  rc=0
  timeout -k 30 180 nix-build -Q --keep-going --no-out-link "${args[@]}" > "/tmp/build-$attempt.log" 2>&1 || rc=$?
  echo "attempt $attempt: nix-build exited with $rc, $(grep -c "^copying path .* from 'https://cache.nixos.org'" "/tmp/build-$attempt.log") substitutions started, $(grep -c '^building ' "/tmp/build-$attempt.log") builds started"
  grep -E 'unable to download|Segmentation|signal' "/tmp/build-$attempt.log" | head -5

  rc=0
  timeout -k 30 300 nix copy --all --to "file:///tmp/cache-$attempt?compression=zstd" > "/tmp/copy-$attempt.log" 2>&1 || rc=$?
  echo "attempt $attempt: nix copy exited with $rc, $(find "/tmp/cache-$attempt" -name '*.narinfo' 2> /dev/null | wc -l) paths copied"
  rm -rf "/tmp/cache-$attempt"

  timeout -k 30 300 nix-collect-garbage > /dev/null 2>&1 || echo "attempt $attempt: nix-collect-garbage failed"
done

for core in /tmp/cores/*.core; do
  [ -e "$core" ] || continue
  echo "== $core"
  case $(basename "$core") in
    nix*) target=(/usr/local/bin/nix) ;;
    *) target=() ;;
  esac
  timeout -k 10 120 lldb --batch "${target[@]}" -c "$core" \
    -o 'thread backtrace all' -o 'disassemble --pc --count 6' -o 'register read' 2>&1 | head -200
done
echo "segfault.sh done"
