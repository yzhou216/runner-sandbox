#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Boots the minimal installer of Nixpkgs at NIXPKGS_REV, with Lix or
# the default Nix as IMPL says, in QEMU with 6 GiB of RAM and an empty
# 16 GiB disk, and runs nixos-install for configuration.nix as a user
# of the live system would, while sample.sh records where the build of
# the probe puts its large file.  Each phase is one argument: build,
# boot, prepare, probe, install <stock|fixed> <MiB>, disko, and
# collect.

set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
impl=${IMPL:?}
rev=${NIXPKGS_REV:?}
work=/nix/vm
out=$work/out
key=$work/id_ed25519
memory=6144

ssh_opts=(
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
  -o ConnectTimeout=10 -o ServerAliveInterval=30 -o LogLevel=ERROR
)

vm() {
  ssh -i "$key" -p 2222 "${ssh_opts[@]}" root@127.0.0.1 "$@"
}

vmu() {
  ssh -i "$key" -p 2222 "${ssh_opts[@]}" nixos@127.0.0.1 "$@"
}

qemu_running() {
  [ -e "$work/qemu.pid" ] && kill -0 "$(cat "$work/qemu.pid")" 2>/dev/null
}

wait_for_ssh() {
  local deadline=$((SECONDS + $1))
  until vm true 2>/dev/null; do
    if ! qemu_running; then
      echo "QEMU exited before SSH came up" >&2
      return 1
    fi
    if ((SECONDS > deadline)); then
      echo "No SSH after $1 seconds" >&2
      return 1
    fi
    sleep 2
  done
  echo "SSH up after $SECONDS seconds"
}

case $1 in
  build)
    sudo install -d -o "$(id -u)" -g "$(id -g)" "$work"
    mkdir -p "$out"
    ssh-keygen -q -t ed25519 -N '' -C build-dir -f "$key"
    nix build --print-out-paths -o "$work/qemu" "github:NixOS/nixpkgs/$rev#qemu_kvm" |
      sed 's|$|/bin|' >>"$GITHUB_PATH"
    nix build --impure -L -o "$work/installer" --file "$here/installer.nix" \
      --argstr rev "$rev" --argstr impl "$impl" --argstr pubKey "$(cat "$key.pub")"
    ls -l "$work"/installer/iso/*.iso | tee "$out/iso.txt"
    ;;

  boot)
    qemu-img create -f qcow2 "$work/target.qcow2" 16G
    iso=$(echo "$work"/installer/iso/*.iso)
    qemu-system-x86_64 -name "build-dir-$impl" \
      -enable-kvm -machine q35 -cpu host -smp 4 -m "$memory" -no-reboot \
      -drive file="$iso",media=cdrom,readonly=on,if=none,id=cd0 \
      -device ide-cd,drive=cd0,bootindex=0 \
      -drive file="$work/target.qcow2",if=virtio,format=qcow2 \
      -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
      -device virtio-net-pci,netdev=net0 \
      -display none -serial file:"$out/serial.log" \
      -pidfile "$work/qemu.pid" -daemonize
    wait_for_ssh 900
    ;;

  prepare)
    vm bash -s <<'EOF' 2>&1 | tee "$out/live.txt"
set -x
nix --version
mkfs.ext4 -q -F -L target /dev/vda
mount /dev/vda /mnt
mkdir -p /mnt/etc/nixos
findmnt -o TARGET,SOURCE,FSTYPE,SIZE -t tmpfs,overlay,squashfs,ext4
df -m / /nix/.rw-store /mnt
free -m
nix --extra-experimental-features nix-command config show |
  grep -E '^(build-dir|temp-dir|sandbox|sandbox-build-dir|nix-path) ' || true
ls -l /nix/var/nix/profiles/per-user/root/ || true
ls -ld /nix/var/nix/b /nix/var/nix/builds || true
EOF
    vmu 'sudo env | grep -E "^TMPDIR=" || echo "TMPDIR unset under sudo"' 2>&1 |
      tee -a "$out/live.txt"
    ;;

  probe)
    # Where a build into the store at /mnt goes, as nixos-install runs
    # it: a build that fails under --keep-failed names the directory it
    # leaves behind
    vm bash -s <<'EOF' 2>&1 | tee "$out/probe.txt"
probe() {
  local expr
  expr='derivation {
    name = "build-dir-probe-'"$(date +%s%N)"'";
    system = "x86_64-linux";
    builder = "/bin/sh";
    args = [ "-c" "exit 1" ];
  }'
  nix-build --store /mnt --no-out-link --keep-failed -E "$expr" "$@" 2>&1 |
    grep -i 'keeping build directory'
}
echo "== Default"
probe
echo "== TMPDIR=/mnt/probe-tmp, as nixos-install exports it"
mkdir -p /mnt/probe-tmp
TMPDIR=/mnt/probe-tmp probe
echo "== --option build-dir /mnt/nix/var/nix/builds"
probe --option build-dir /mnt/nix/var/nix/builds
echo "== --option build-dir /mnt/first --option build-dir /mnt/second"
probe --option build-dir /mnt/first --option build-dir /mnt/second
EOF
    ;;

  install)
    variant=$2
    size=$3
    nonce="$impl-$variant-$(date +%s)"
    log=$out/install-$variant.log
    sed -e "s/@NONCE@/$nonce/" -e "s/@SIZE@/$size/" "$here/configuration.nix" |
      vm 'cat >/mnt/etc/nixos/configuration.nix'
    installer=nixos-install
    if [ "$variant" = fixed ]; then
      vm 'cat "$(readlink -f "$(command -v nixos-install)")"' >"$work/nixos-install"
      patch "$work/nixos-install" "$here/fix.patch"
      vm 'install -m 755 /dev/stdin /tmp/nixos-install-fixed' <"$work/nixos-install"
      installer=/tmp/nixos-install-fixed
    fi
    vm 'cat >/root/sample.sh' <"$here/sample.sh"
    vm rm -f /root/stop-sampling
    vm bash /root/sample.sh >"$out/sample-$variant.log" 2>&1 &
    sampler=$!

    status=0
    timeout 60m "${BASH_SOURCE[0]}" vmu-install "$installer" 2>&1 | tee "$log" ||
      status=$?

    vm touch /root/stop-sampling
    wait "$sampler" || true
    {
      echo "impl=$impl variant=$variant size=$size status=$status"
      echo "Largest temporary file seen, and where:"
      grep -o 'big=\[[^]]*\]' "$out/sample-$variant.log" | grep -v 'big=\[\]' | tail -n 1
      echo "Peak MiB used on / of the live system and on /mnt:"
      awk '{ for (i = 2; i <= NF; i++) { split($i, kv, "="); if (kv[2] ~ /^[0-9]+$/ && kv[2] + 0 > max[kv[1]] + 0) max[kv[1]] = kv[2] } }
        END { for (k in max) printf "%s=%s ", k, max[k]; print "" }' "$out/sample-$variant.log"
      echo "Report of the probe from its build log:"
      grep '^probe:' "$log" || grep 'probe:' "$log" || echo "none in the log"
      echo "Report of the probe in the store on the target:"
      vm "cat /mnt/nix/store/*-build-dir-probe-$nonce/report" || echo "no output"
      vm 'df -m / /mnt' || true
    } 2>&1 | tee "$out/result-$variant.txt"
    # A failed install is a finding, but one where the probe never ran
    # is a failure of the harness
    grep -q 'probe: pwd=' "$log"
    ;;

  vmu-install)
    # A command of its own, for timeout to run
    vmu "sudo $2 --no-root-passwd --no-bootloader --no-channel-copy \
      -I nixpkgs=/nix/var/nix/profiles/per-user/root/channels/nixos"
    ;;

  disko)
    vm 'cat >/root/flake-metadata.sh' <"$here/flake-metadata.sh"
    # disko-install of the live system with fix.patch of
    # disko-install-fix, behind a copy of its wrapper
    vm 'cat "$(dirname "$(readlink -f "$(command -v disko-install)")")/.disko-install-wrapped"' \
      >"$work/disko-install-unwrapped"
    patch "$work/disko-install-unwrapped" "$here/../disko-install-fix/fix.patch"
    vm 'install -m 755 /dev/stdin /tmp/disko-install-unwrapped-fixed' <"$work/disko-install-unwrapped"
    vm 'sed -E "s|/nix/store/[^\"]*/bin/\.disko-install-wrapped|/tmp/disko-install-unwrapped-fixed|" \
      "$(readlink -f "$(command -v disko-install)")" | install -m 755 /dev/stdin /tmp/disko-install-fixed
      grep -n "exec" /tmp/disko-install-fixed'
    # As the nixos user would run it, with sudo
    vmu 'sudo bash -s' <"$here/disko-guest.sh" 2>&1 | tee "$out/disko.txt"
    ;;

  collect)
    if qemu_running; then
      vm 'journalctl -b --no-pager' >"$out/journal.txt" 2>&1 || true
    fi
    tar -C "$work" -cf "$GITHUB_WORKSPACE/build-dir-$impl.tar" out
    ;;

  *)
    echo "Unknown phase: $1" >&2
    exit 1
    ;;
esac
