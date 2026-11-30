#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Boots the bcachefs-iso installer of the flake in a QEMU virtual
# machine with 8 GiB of RAM and an empty 100 GiB NVMe disk, and
# installs galago from inside it, as from a live USB drive, while
# sample.sh records memory and tmpfs use.  Each phase is one argument:
# build, installer, run <method>, probe, boot, and collect.  The
# methods are disko-install and nixos-anywhere, aimed at the live
# system itself, and script, which runs scripts/nixos_install.sh of
# the flake.  FLAKE names the flake revision to build the installer
# from, and FLAKE_DIR is its clone, which goes into the live system.

set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
flake=${FLAKE:?}
flake_dir=${FLAKE_DIR:?}
# On the large /nix volume of nothing-but-nix
work=/nix/vm
out=$work/out
key=$work/id_ed25519
memory=8192

ssh_opts=(
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
  -o ConnectTimeout=10 -o ServerAliveInterval=30 -o LogLevel=ERROR
)

# Root on the virtual machine
vm() {
  ssh -i "$key" -p 2222 "${ssh_opts[@]}" root@127.0.0.1 "$@"
}

# User nixos of the live system, who runs the install as the owner of
# the clone of the flake would; a command rather than a function, for
# timeout to run
vmu=(ssh -i "$key" -p 2222 "${ssh_opts[@]}" nixos@127.0.0.1)

qemu_running() {
  [ -e "$work/qemu.pid" ] && kill -0 "$(cat "$work/qemu.pid")" 2>/dev/null
}

wait_for_exit() {
  local deadline=$((SECONDS + $1))
  while qemu_running; do
    if ((SECONDS > deadline)); then
      echo "Virtual machine still running after $1 seconds" >&2
      return 1
    fi
    sleep 2
  done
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

start_qemu() {
  local name=$1
  shift
  local ovmf
  ovmf=$(cat "$work/ovmf")/FV
  rm -f "$work/monitor.sock"
  qemu-system-x86_64 -name "galago-$name" \
    -enable-kvm -machine q35 -cpu host -smp 4 -m "$memory" -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file="$ovmf/OVMF_CODE.fd" \
    -drive if=pflash,format=raw,file="$work/OVMF_VARS.fd" \
    -drive file="$work/nvme.qcow2",if=none,id=nvm,format=qcow2,discard=unmap \
    -device nvme,serial=galagovm0001,drive=nvm \
    "$@" \
    -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
    -device virtio-net-pci,netdev=net0 \
    -vga std -display none \
    -serial file:"$out/serial-$name.log" \
    -monitor unix:"$work/monitor.sock",server,nowait \
    -pidfile "$work/qemu.pid" -daemonize
}

# Largest value of each key=value field in a log of sample.sh
peaks() {
  awk '{
    for (i = 2; i <= NF; i++) {
      split($i, kv, "=")
      if (kv[2] ~ /^[0-9.]+$/ && (!(kv[1] in max) || kv[2] + 0 > max[kv[1]] + 0))
        max[kv[1]] = kv[2]
    }
  }
  END {
    n = split("inuse shmem swap rwstore root tmp livebuild target tgtbuild psi", keys, " ")
    for (j = 1; j <= n; j++)
      if (keys[j] in max)
        printf "%s=%s ", keys[j], max[keys[j]]
    print ""
  }' "$1"
}

state_report() {
  vm 'set -x
    free -m
    df -m / /nix/.rw-store /mnt /mnt/disko-install-root
    swapon --show
    du -sxm /nix/.rw-store/store /tmp /nix/var/nix/b /root/.cache /home/nixos/.cache
    du -sxm /root/.cache/nix/* /root/.cache/nix/gitv3/*
    ls /nix/.rw-store/store | wc -l
    ls -d /nix/store/*-nixpkgs-patched /nix/store/*-disko-patched /nix/store/*-nixos-system-galago-*
    ls -d /mnt/nix/store/*-nixpkgs-patched /mnt/nix/store/*-disko-patched /mnt/nix/store/*-nixos-system-galago-*
    ls -la /mnt /mnt/nix/var/nix/b
    journalctl -k -o short-monotonic --no-pager --grep "oom|out of memory|killed process|no space"' 2>&1 || true
}

case $1 in
  build)
    sudo install -d -o "$(id -u)" -g "$(id -g)" "$work"
    # Avoid copy-on-write under the disk image of the virtual machine
    chattr +C "$work" || true
    mkdir -p "$out"
    ssh-keygen -q -t ed25519 -N '' -C galago-install -f "$key"

    nix build --print-out-paths -o "$work/tools" --inputs-from "$flake" \
      nixpkgs#qemu_kvm nixpkgs#socat |
      sed 's|$|/bin|' >>"$GITHUB_PATH"
    nix build --print-out-paths -o "$work/ovmf-fd" --inputs-from "$flake" \
      nixpkgs#OVMF.fd >"$work/ovmf"

    nix build --impure -L -o "$work/installer" --file "$here/installer.nix" \
      --argstr flake "$flake" --argstr pubKey "$(cat "$key.pub")"
    ls -l "$work"/installer/iso/*.iso | tee "$out/iso.txt"
    df -h /nix
    ;;

  installer)
    qemu-img create -f qcow2 "$work/nvme.qcow2" 100G
    install -m 644 "$(cat "$work/ovmf")/FV/OVMF_VARS.fd" "$work/OVMF_VARS.fd"
    iso=$(echo "$work"/installer/iso/*.iso)
    start_qemu installer \
      -drive file="$iso",media=cdrom,readonly=on,if=none,id=cd0 \
      -device ide-cd,drive=cd0,bootindex=0
    wait_for_ssh 900
    # The clone of the flake, as the nixos user would make it
    tar -C "$flake_dir" -c . |
      "${vmu[@]}" 'mkdir ~/flake && tar -C ~/flake -x && git -C ~/flake log --oneline -3'
    {
      vm 'uname -r; grep VARIANT /etc/os-release; nix --version; lsblk
        findmnt -o TARGET,SOURCE,FSTYPE,SIZE,OPTIONS -t tmpfs,overlay,squashfs
        free -m
        nix config show | grep -E "^(build-dir|temp-dir|sandbox|substituters|accept-flake-config) "
        systemctl is-active display-manager.service' || true
      "${vmu[@]}" 'sudo env | grep -E "^TMPDIR=" || echo "TMPDIR unset under sudo"'
    } 2>&1 | tee "$out/installer.txt"
    ;;

  run)
    method=$2
    log=$out/run-$method.log
    vm 'cat >/root/sample.sh' <"$here/sample.sh"
    state_report >"$out/before-$method.txt"

    rm -f "$work/stop-sampling"
    (
      while [ ! -e "$work/stop-sampling" ] && qemu_running; do
        # Reconnects if the connection drops
        vm bash /root/sample.sh || true
        sleep 2
      done
    ) >>"$out/mem-$method.log" 2>&1 &
    sampler=$!

    start=$SECONDS
    status=0
    case $method in
      disko-install)
        # The flake metadata that disko-install reads names a store
        # path that Lix 2.95 does not create, so put the source there
        timeout 150m "${vmu[@]}" 'sudo nix flake prefetch ~/flake &&
          sudo disko-install --flake ~/flake#galago \
            --disk disk1 /dev/nvme0n1' 2>&1 | tee "$log" || status=$?
        ;;
      nixos-anywhere)
        # The key of the runner, which root of the live system takes
        "${vmu[@]}" 'mkdir -p -m 700 ~/.ssh && install -m 600 /dev/stdin ~/.ssh/id_ed25519' <"$key"
        # patched.nix needs impure evaluation, which nixos-anywhere
        # has no flag for
        timeout 150m "${vmu[@]}" 'nixos-anywhere --flake ~/flake#galago \
          --option pure-eval false -i ~/.ssh/id_ed25519 \
          --ssh-option StrictHostKeyChecking=no \
          --ssh-option UserKnownHostsFile=/dev/null \
          --target-host root@127.0.0.1' 2>&1 | tee "$log" || status=$?
        ;;
      script)
        # Answers the prompt of disko before it wipes the disk
        timeout 240m "${vmu[@]}" 'echo yes | sudo ~/flake/scripts/nixos_install.sh galago' \
          2>&1 | tee "$log" || status=$?
        ;;
      *)
        echo "Unknown method: $method" >&2
        exit 1
        ;;
    esac
    elapsed=$((SECONDS - start))

    touch "$work/stop-sampling"
    vm touch /root/stop-sampling || true
    sleep 10
    pkill -P "$sampler" || true
    kill "$sampler" 2>/dev/null || true
    vm rm -f /root/stop-sampling || true

    state_report >"$out/after-$method.txt"
    {
      echo "method=$method status=$status seconds=$elapsed"
      echo "RAM of the virtual machine: $memory MiB"
      echo "Peaks in MiB: $(peaks "$out/mem-$method.log")"
    } | tee "$out/result-$method.txt"

    if [ "$method" = script ]; then
      test "$status" -eq 0
      # Store path that the system profile on the disk points to
      vm 'readlink /mnt/nix/var/nix/profiles/$(readlink /mnt/nix/var/nix/profiles/system)' |
        tee "$out/installed.txt"
    else
      # The failure has to come from the lack of space or memory, not
      # from the harness or a timeout
      if [ "$status" -eq 0 ]; then
        echo "$method installed galago, against the expectation" >&2
        exit 1
      fi
      # Leaving out the trace of the commands of state_report
      cat "$log" "$out/after-$method.txt" | grep -v '^+ ' |
        grep -iE 'no space left|out of memory|cannot allocate|oom-kill|oom_reaper' |
        sort | uniq -c | sort -rn | head -n 20 | tee "$out/evidence-$method.txt"
      test -s "$out/evidence-$method.txt"
    fi
    ;;

  probe)
    # Where Lix creates the build directory of a build into the store
    # on the target, without and with build-dir: a build that fails
    # under --keep-failed names the directory it leaves behind
    vm bash -s <<'EOF' 2>&1 | tee "$out/probe.txt"
probe() {
  local expr
  expr='derivation {
    name = "build-dir-probe-'"$(date +%s%N)"'";
    system = "x86_64-linux";
    builder = "/bin/sh";
    args = [ "-c" "exit 1" ];
  }'
  nix build --store /mnt --no-link --impure --keep-failed --expr "$expr" "$@" 2>&1 |
    grep -i 'keeping build directory'
}
echo "== Without build-dir"
probe
echo "== With build-dir on the target"
probe --option build-dir /mnt/nix/var/nix/b
EOF
    grep -q "keeping build directory '/nix/var/nix/b/" "$out/probe.txt"
    grep -q "keeping build directory '/mnt/nix/var/nix/b/" "$out/probe.txt"
    ;;

  boot)
    installed=$(cat "$out/installed.txt")
    vm 'install -d -m 700 /mnt/root/.ssh &&
      install -m 600 /dev/stdin /mnt/root/.ssh/authorized_keys' <"$key.pub"
    vm 'umount -R /mnt; swapoff -a; systemctl poweroff' || true
    wait_for_exit 300
    # No installer this time: OVMF has to find systemd-boot on the disk
    start_qemu disk
    wait_for_ssh 900
    vm 'cat >/root/check.sh' <"$here/check.sh"
    vm bash /root/check.sh "$installed" </dev/null | tee "$out/check.txt"
    # Fail if the checks did not run to the end
    grep -qx '== Done' "$out/check.txt"
    ;;

  collect)
    if qemu_running; then
      echo "screendump $out/screen.ppm" | socat - UNIX-CONNECT:"$work/monitor.sock" || true
      sleep 2
      vm 'journalctl -b --no-pager' >"$out/journal-final.txt" 2>&1 || true
    fi
    du -h "$work/nvme.qcow2" >"$out/disk.txt" 2>&1 || true
    tar -C "$work" -cf "$GITHUB_WORKSPACE/galago-install.tar" out
    ;;

  *)
    echo "Unknown phase: $1" >&2
    exit 1
    ;;
esac
