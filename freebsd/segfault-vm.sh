#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Boots FreeBSD 15.1 with anyvm once for each QEMU CPU model in $MODELS
# (separated by spaces), runs segfault.sh in it and powers it off, to find a
# model under which Nix works on every runner.  Each virtual machine gets an
# SSH name of its own, since anyvm may forward a different port each time.
set -uo pipefail

lscpu | grep -E '^(Vendor ID|Model name)'
n=0
for model in $MODELS; do
  n=$((n + 1))
  vm=freebsd-$n
  echo "== $model"
  if ! timeout 600 python3 "$RUNNER_TEMP/anyvm.py" --os freebsd --release 15.1 \
    --builder "$BUILDER_VERSION" --mem 14336 --cpu-type "$model" --snapshot --vnc off \
    --ssh-name "$vm" -d > "$RUNNER_TEMP/anyvm-$n.log" 2>&1; then
    echo "$model: the virtual machine did not start"
    tail -n 5 "$RUNNER_TEMP/anyvm-$n.log"
  else
    rc=0
    timeout -k 10 1200 ssh "$vm" 'pkg install -y nix bash ca_root_nss > /dev/null' &&
      ssh "$vm" 'cat > /tmp/segfault.sh' < freebsd/segfault.sh &&
      timeout -k 10 1200 ssh "$vm" "REV=$REV ATTRS='$ATTRS' bash /tmp/segfault.sh" < /dev/null || rc=$?
    echo "$model: exit $rc"
  fi
  pkill -f qemu-system-x86_64 || true
  sleep 10
done
