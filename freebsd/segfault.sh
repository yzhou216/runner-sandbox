#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Why Nix segfaulted or hung in the FreeBSD virtual machine once nix.conf set
# ssl-cert-file (runs 47748692059 and 47751205703), but not without it (run
# 47732932351).  The first minutes of build.sh's work, each from an empty
# store: as in run 47732932351, then with ca_root_nss installed, then with
# ssl-cert-file naming its bundle, then as in run 47732932351 again.  A
# command that overruns its time gets the stacks of every Nix process printed
# before it is killed, and every core dump gets a backtrace.
set -uo pipefail

sysctl hw.model hw.ncpu
pkg info -q nix curl

mkdir -p /tmp/cores
sysctl kern.corefile=/tmp/cores/%N.%P.core
ulimit -c unlimited

export NIX_CONF_DIR=/usr/local/etc/nix
mkdir -p "$NIX_CONF_DIR"

echo "fetching Nixpkgs"
timeout -k 10 120 fetch -q -o /tmp/nixpkgs.tar.gz "https://github.com/yzhou216/nixpkgs/archive/$REV.tar.gz" || exit 1
mkdir /tmp/nixpkgs
tar -xzf /tmp/nixpkgs.tar.gz -C /tmp/nixpkgs --strip-components 1 || exit 1
cd /tmp/nixpkgs
export NIXPKGS_ALLOW_UNSUPPORTED_SYSTEM=1

args=()
for attr in $ATTRS; do args+=(-A "$attr"); done

# Runs the command after $1 and $2 for at most $1 seconds with its output in
# the file $2, and returns its status, or 124 after printing the stacks of
# every Nix process and killing them
limited() {
  local seconds=$1 log=$2
  shift 2
  "$@" > "$log" 2>&1 &
  local pid=$! waited=0
  while kill -0 "$pid" 2> /dev/null; do
    if [ "$waited" -ge "$seconds" ]; then
      echo "still running after $seconds seconds; tail of the log:"
      tail -n 5 "$log"
      for nix in $(pgrep nix); do
        echo "-- process $nix: $(ps -o command= -p "$nix")"
        procstat -kk "$nix"
        timeout -k 10 120 lldb --batch -p "$nix" -o 'thread backtrace all' -o 'process detach' 2>&1 | head -150
      done
      pkill -9 nix
      wait "$pid"
      return 124
    fi
    sleep 5
    waited=$((waited + 5))
  done
  wait "$pid"
}

variant() {
  local name=$1 rc
  {
    echo 'build-users-group ='
    echo 'sandbox = false'
    echo 'experimental-features = nix-command'
    echo 'substituters = https://cache.nixos.org'
    echo 'trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY='
    echo 'max-jobs = 2'
    echo 'cores = 4'
    if [ "$name" = cafile ]; then
      echo 'ssl-cert-file = /usr/local/share/certs/ca-root-nss.crt'
    fi
  } > "$NIX_CONF_DIR/nix.conf"

  echo "== $name"
  rc=0
  limited 240 "/tmp/build-$name.log" nix-build -Q --keep-going --no-out-link "${args[@]}" || rc=$?
  echo "$name: nix-build exited with $rc, $(grep -c "^copying path .* from 'https://cache.nixos.org'" "/tmp/build-$name.log") substitutions and $(grep -c '^building ' "/tmp/build-$name.log") builds started"
  grep -E 'unable to download|curl error|Segmentation|signal' "/tmp/build-$name.log" | head -5

  rc=0
  limited 300 "/tmp/copy-$name.log" nix copy --all --to "file:///tmp/cache-$name?compression=zstd" || rc=$?
  echo "$name: nix copy exited with $rc, $(find "/tmp/cache-$name" -name '*.narinfo' 2> /dev/null | wc -l) paths copied"
  rm -rf "/tmp/cache-$name"

  limited 300 /tmp/gc.log nix-collect-garbage || echo "$name: nix-collect-garbage failed"
}

variant plain
pkg install -y ca_root_nss > /dev/null
variant nss
variant cafile
variant again

echo "== kernel messages"
dmesg | grep -E 'signal|pid [0-9]+' | tail -n 20

for core in /tmp/cores/*.core; do
  [ -e "$core" ] || continue
  echo "== $core"
  ls -l "$core"
  case $(basename "$core") in
    nix*) target=(/usr/local/bin/nix) ;;
    *) target=() ;;
  esac
  timeout -k 10 120 lldb --batch "${target[@]}" -c "$core" \
    -o 'thread backtrace all' -o 'disassemble --pc --count 6' 2>&1 | head -200
done
echo "segfault.sh done"
