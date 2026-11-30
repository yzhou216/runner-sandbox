#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Boots a virtual machine of vm.nix, which powers itself off after its
# probe, keeps its serial console in <out>/serial.log, and checks the
# report of the probe.
#
# Usage: run.sh <router|iso> <result of vm.nix> <out>
set -uo pipefail

vm=$1
result=$2
out=$3
mkdir -p "$out"
# On the large /nix volume of nothing-but-nix
work=/nix/vm-$vm
sudo mkdir -p "$work" && sudo chown "$(id -u)" "$work"
cd "$work" || exit 1

case $vm in
  router) cmd=("$result/bin/disko-vm") ;;
  iso) cmd=("$result"/bin/run-*-vm) ;;
  *) exit 2 ;;
esac

export TMPDIR=$work
# /tmp/shared of the virtual machine, where the probe writes its report
export SHARED_DIR=$work/shared
mkdir -p "$SHARED_DIR"
# QEMU keeps its monitor and the serial console on standard input and
# output, so give it an input that stays open
timeout 1800 "${cmd[@]}" < <(sleep 3600) >"$out/serial.log" 2>&1
echo "virtual machine exited with status $?"

if [ -s "$SHARED_DIR/probe.txt" ]; then
  cp "$SHARED_DIR/probe.txt" "$out/probe.txt"
else
  tr -d '\r' <"$out/serial.log" | sed -n '/PROBE-BEGIN/,/PROBE-END/p' >"$out/probe.txt"
fi
cat "$out/probe.txt"

failed=0
expect() { # description, extended regular expression
  if grep -qE "$2" "$out/probe.txt"; then
    echo "PASS: $1"
  else
    echo "FAIL: $1"
    failed=1
  fi
}
expect "the probe finished" '^PROBE-END'
case $vm in
  router)
    for u in iwd.service tailscaled.service makima.service; do
      expect "$u is running" "^PROBE unit $u: active running"
    done
    expect "the bcachefs module is for 7.4-rc4" '^PROBE vermagic: 7\.4\.0-rc4 '
    expect "the snapper timeline is active" '^PROBE unit snapper-timeline.timer: active'
    expect "snapper has the home configuration" '^SUBVOLUME="?/home/yiyu'
    expect "snapper made a snapshot of /home/yiyu" 'sandbox-probe'
    expect "main.conf of iwd holds AddressRandomization alone" '^AddressRandomization=once'
    if grep -qE '^\[(IPv6|Settings)\]' "$out/probe.txt"; then
      echo "FAIL: main.conf of iwd has a per-network group"
      failed=1
    fi
    ;;
  iso)
    for u in sshd.service NetworkManager.service iwd.service; do
      expect "$u is running" "^PROBE unit $u: active running"
    done
    for p in git bcachefs; do
      expect "$p is installed" "^PROBE command $p: /"
    done
    expect "the bcachefs module is for 7.3.6" '^PROBE vermagic: 7\.3\.6 '
    expect "the kernel has bcachefs" '^PROBE bcachefs in /proc/filesystems: 1'
    expect "a bcachefs filesystem was written" '^PROBE bcachefs write: probe'
    ;;
esac
exit "$failed"
