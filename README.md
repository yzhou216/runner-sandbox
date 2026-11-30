<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# nixos-install-build-dir: where nixos-install builds under Lix 2.95.4 and Nix 2.35.6, and the disko-install failure

This session boots the installation-cd-minimal-new-kernel-no-zfs installer
of Nixpkgs e713fda (head of nixos-unstable, with the same nixos-install.sh,
Lix 2.95.4, and Nix 2.35.6 as master 7ea2d82) in QEMU with KVM, 6 GiB of RAM,
and an empty 16 GiB ext4 disk at /mnt, once with `nix.package = pkgs.lix`
and once with the default Nix.  As the nixos user with sudo, it runs
`nixos-install --no-root-passwd --no-bootloader --no-channel-copy` for
`nixos-install-build-dir/configuration.nix`, a tiny system with one
derivation that must build locally: it reports its build directory and
writes 4096 MiB into it, more than the 2960 MiB tmpfs at / holds.
`sample.sh` records where that file appears.  Runners: `ubuntu-latest`.

The live systems: `/` tmpfs of 2960 MiB, TMPDIR unset under sudo,
`build-dir = /nix/var/nix/b` under Lix and unset under Nix.

| Implementation | nixos-install | Run | Result | Build directory |
| --- | --- | --- | --- | --- |
| Lix 2.95.4 | as it is | 46382781552 | ENOSPC in the build, exit 1 | `/nix/var/nix/b/...` on the live tmpfs |
| Lix 2.95.4 | with `fix.patch` | 46382781552 | installed | `/mnt/nix/var/nix/builds/...` on ext4 |
| Nix 2.35.6 | as it is | 46382781552 | installed | `/mnt/nix/var/nix/builds/nix-.../build` on ext4 |
| Nix 2.35.6 | with `fix.patch` | 46382781552 | installed | `/mnt/nix/var/nix/builds/nix-.../build` on ext4 |

- Under Lix, the file reached 3077427200 bytes in
  `/nix/var/nix/b/09s205wpymlwn867acvpx430k4/b/big`, / of the live system
  reached 2960 of 2960 MiB, and dd failed with "No space left on device".
  The mountinfo of the sandbox shows `/build` backed by
  `/nix/var/nix/b/09s205wpymlwn867acvpx430k4/b` on tmpfs.
- The probe step builds into `--store /mnt` with `--keep-failed`.  Lix
  keeps the directory in `/nix/var/nix/b` by default and with
  `TMPDIR=/mnt/probe-tmp`, and in `/mnt/nix/var/nix/builds` with
  `--option build-dir`.  Nix keeps it in `/mnt/nix/var/nix/builds` in all
  three cases.  Under both, the last of two `--option build-dir` wins.
- `fix.patch` passes `--option build-dir "$mountPoint/nix/var/nix/builds"`
  ahead of the other flags of nixos-install.

The disko-install failure:

- Run 46382781552, job flake-metadata, on the runner without a virtual
  machine: the path that `nix flake metadata --json` of Nix 2.35.6 reports
  for a fresh git flake does not exist, and `builtins.getFlake` of it in a
  second process fails with `opening file "...-source": No such file or
  directory`.  Under Lix 2.95.4 the path exists.
- Run 46383205148: disko master b4b178f (whose disko-install is the same as
  v1.13.0) in dry-run mode on a fresh flake without nixosConfigurations.
  With Nix 2.35.6 in PATH it fails on the missing source path; with
  `disko-install-fix/fix.patch`, which takes the path from
  `nix flake prefetch --json`, it gets to the missing attribute.  Under Lix
  both get to the missing attribute.
- Run 46384133874, the Lix installer, as the nixos user with sudo: the
  wrapper of `/nix/store/sq728m3fm9c20rrn0wcn7bld88hmajq7-disko-1.13.0`
  puts `nix-2.35.6/bin` first in PATH, and disko-install fails with the
  same error as on the bcachefs-iso of session
  `flake/2026-11-30-install-build-on-target`.  The patched copy and
  `nix flake prefetch` with Lix first both get past getFlake.
- Run 46382781552 ran the disko part as root over SSH rather than with
  sudo: Nix 2.35.6 refused the repositories of the nixos user ("not owned
  by current user"), so that part of the run shows nothing about the bug.
