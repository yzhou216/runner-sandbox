#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Boots FreeBSD 15.1 with anyvm, with AVX-512 hidden from the guest ($1 is
# hidden) or shown as the host has it ($1 is shown), runs segfault.sh in it and
# powers it off.  anyvm hides AVX-512 by itself only on nested AMD hosts.
set -uo pipefail

host_cpu=host,kvm=on,l3-cache=on,+hypervisor,migratable=no,+invtsc
no_avx512=-avx512f,-avx512dq,-avx512ifma,-avx512cd,-avx512bw,-avx512vl,-avx512vbmi,-avx512vbmi2,-avx512vnni,-avx512bitalg,-avx512-vpopcntdq,-avx512-bf16,-avx512-fp16,-avx512-vp2intersect
case $1 in
  hidden) cpu=$host_cpu,$no_avx512 ;;
  shown) cpu=$host_cpu ;;
  *) echo "usage: $0 hidden|shown" >&2; exit 2 ;;
esac
vm=freebsd-$1

python3 "$RUNNER_TEMP/anyvm.py" --os freebsd --release 15.1 --builder "$BUILDER_VERSION" \
  --mem 14336 --cpu-type "$cpu" --snapshot --vnc off --ssh-name "$vm" -d || exit 1

rc=0
ssh "$vm" mkdir -p /work &&
  rsync -a --exclude .git --rsync-path=/usr/local/bin/rsync "$GITHUB_WORKSPACE/" "$vm:/work/" &&
  timeout -k 10 1500 ssh "$vm" "pkg install -y nix bash ca_root_nss > /dev/null && cd /work && REV=$REV ATTRS='$ATTRS' bash freebsd/segfault.sh" || rc=$?
echo "$1: exit $rc"

pkill -f qemu-system-x86_64 || true
sleep 10
exit "$rc"
