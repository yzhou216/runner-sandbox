<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# galago-install: installing galago from the bcachefs-iso live system in 8 GiB of RAM

This session boots the bcachefs-iso installer of
[yzhou216/flake](https://github.com/yzhou216/flake) at master a356297 in
QEMU with KVM, 8 GiB of RAM, and an empty 100 GiB NVMe disk, and installs
galago from inside it as from a live USB drive: with disko-install, with
nixos-anywhere aimed at the live system itself, and with
`scripts/nixos_install.sh` of the local commit install/build-on-target,
which runs disko and then `nixos-install --impure --option build-dir
/mnt/nix/var/nix/b`.  `galago-install/sample.sh` records memory and tmpfs
use every 5 seconds over SSH.  After the script, galago boots from its
disk and `galago-install/check.sh` checks it.

- The installer is the flake's own ISO, desktop included, with the key of
  the runner and the serial console added (`galago-install/installer.nix`).
- galago runs `linuxPackages_latest` in place of `linuxPackages_testing`,
  whose bcachefs module fails to build at a356297, and logs to the serial
  console (`galago-install/test.patch`).  The disk layout is master's plain
  bcachefs one.
- The flake goes into the live system as the nixos user's clone, and each
  method runs from it as a user would: `sudo disko-install`,
  `nixos-anywhere` as nixos, and `sudo scripts/nixos_install.sh galago`.
- disko-install on this ISO first fails on its own: the path that its
  `nix flake metadata` reports does not exist under Lix 2.95.4, so the job
  runs `nix flake prefetch` on the clone first.
- nixos-anywhere has no `--impure`, so it gets `--option pure-eval false`.

The live system: Lix 2.95.4, `build-dir = /nix/var/nix/b`, TMPDIR unset
under sudo, 7930 MiB of RAM, `/` and `/nix/.rw-store` tmpfs of 3.9 GiB
each, and 3.9 GiB of zram swap.

Peaks in MiB, where `inuse` is MemTotal minus MemAvailable, `rwstore` is
the tmpfs under the overlay of `/nix/store`, and `psi` is the full memory
pressure over 10 seconds, in percent:

| Method | Run | Result | inuse | swap | rwstore | / | live build dir | psi |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| nixos-anywhere | 46366893165 | ENOSPC after 248 s | 7233 | 1169 | 3439 | 782 | 344 | 26.0 |
| disko-install | 46368300074 | ENOSPC after 298 s | 7466 | 3385 | 3666 | 856 | 0 | 45.8 |
| nixos-anywhere | 46368300074 | ENOSPC after 266 s | 7288 | 1660 | 3938 | 781 | 344 | 32.7 |
| script | 46368300074 | installed in 852 s, booted | 5437 | 3665 | 689 | 666 | 0 | 12.2 |
| script | 46374211587 | installed in 1030 s, booted | 5543 | 2497 | 689 | 666 | 0 | 18.4 |

- disko-install and nixos-anywhere fetch 2433 and 2371 paths (34.6 and
  34.1 GiB unpacked) into the live store and fail with "No space left on
  device" once `/nix/.rw-store` fills.
- The script fetches 3256 paths (40331 MiB unpacked) and builds 445
  derivations into `/mnt`; the target filesystem reaches 15.2 GiB used.
  The live store grows only during the evaluation by disko, to 689 MiB.
  Build directories reach 359 MiB on the target and none on the live
  system.  `/root/.cache/nix` takes 506 MiB for the fetchGit clone of
  Emacs in `gitv3` and 72 MiB of tarballs.  The swap in use is zram only.
- The probe of 46374211587 shows that without `build-dir` Lix keeps the
  build directory of a build into the store at `/mnt` in
  `/nix/var/nix/b` of the live system, and with it in
  `/mnt/nix/var/nix/b`.
- The booted galago runs the system that nixos-install installed, with
  `/` and `/nix` on bcachefs and systemd-boot installed.

Other runs:

- 46365761274: no result, since `timeout` could not run a shell function.
- 46365877873 and 46374246521: the flake-check series of the commit on
  a356297, the draft and then the final tree.  The treefmt check passes,
  `nix fmt` changes nothing on either run, and every machine evaluates to
  the same derivations.
- 46374211587 tested e4a3dd0; its message was amended after that to
  9314d58, whose tree is the same, and which `galago-install/fix.patch`
  holds.
