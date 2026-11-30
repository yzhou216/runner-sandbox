<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake refactor2/nixos: eight NixOS cleanups on e2503c4, with builds and VM boots of router and bcachefs-iso

This session checks the branch refactor2/nixos of
[yiyuz/flake](https://gitlab.com/yiyuz/flake), eight commits on master
e2503c4:

1. `b004f19 bcachefs-iso: patch the bcachefs module for linux 7.4 as well`
   (the override moves to `modules/nixos/bcachefs`, imported by tty and
   bcachefs-iso, and clears `meta.broken`)
2. `94c4f34 nixos: drop the per-network keys from the main.conf of iwd`
3. `b59f67b graphic: move the emacs overlays out of tty`
4. `806df4b tty: drop programs.neovim, which adds nothing to the neovim package`
5. `0e675f8 disko: move the snapper configuration next to the subvolumes`
6. `d94b264 bcachefs-iso: drop the settings that the installer profiles set`
7. `c1d6bc4 disko: drop the partition names that default to their attributes`
8. `8ebaf35 workstation: enable tailscale on both platforms from one place`

## Harness

- `flake-check/` and `.github/workflows/flake-check.yml` and
  `flake-series.yml` come from `flake/2026-11-30-group8-disko`, with the
  base at e2503c4, no `base.patch`, and `flake-check-at` running
  `nix flake check` at commit 8 and for flake.patch.  `targets` adds
  `system.path` and `boot.bcachefs.modulePackage` of galago, router, and
  bcachefs-iso.
- `flake-check/build.nix` has `configReport` (the settings that the
  commits touch on each machine, before and after, with
  `/etc/iwd/main.conf` as built), `systemPathCompare` (every file and link
  of the system path of router and bcachefs-iso, before and after), and
  `isoModuleReport` (the patches, vermagic, and module tree entry of the
  bcachefs module of bcachefs-iso).
- `refactor2-vm/` and `.github/workflows/flake-refactor2-vm.yml` boot two
  virtual machines with KVM from `refactor2-vm/flake.patch`: router's
  `vmWithDisko`, which boots the bcachefs layout from disko's images, and
  bcachefs-iso's configuration with `qemu-vm.nix`.  A probe service in
  each reports to `/tmp/shared/probe.txt`, then powers off, and `run.sh`
  checks the report.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46511041516 | Series of the first version.  The derivation tables are those of run 46515339306 below; the treefmt check failed from commit 1 on, since nixfmt expands `prevAttrs.meta // { broken = false; }` onto three lines, and so did `nix flake check` at commit 8 |
| 46511041679 | flake.patch of the first version, `[build]`: the same derivations as the final version.  Built the bcachefs module of bcachefs-iso (`jrg504ry...-bcachefs-7.3.6-1.39.7`, with compat-6.18.64, compat-7.3.6, and bcachefs-linux-7.4.patch, vermagic `7.3.6 SMP preempt mod_unload`, in the module tree of the image), router's toplevel (`nikqp18p...`), and `packages.x86_64-linux.bcachefs-iso` (`d57dn76s...`), with `configReport` and `systemPathCompare`, below |
| 46513699655 | First VM boots: both machines booted and powered off, but the probe wrote to `/dev/ttyS0` with `StandardOutput=tty`, and nothing reached the serial log, so every check failed |
| 46515339306 | Series of the final version: every commit passes the treefmt check, `nix fmt` changes nothing twice, and `nix flake check --impure --all-systems --keep-going` passed at commit 8; commit 8 leaves iris and lexi the same on macOS.  Per commit, below |
| 46515339649 | flake.patch of the final version: the treefmt check and `nix flake check` passed; nixfmt and deadnix clean, statix unchanged at 7 lines |
| 46515712890 | VM boots with the report in the shared directory: all checks passed on both machines, below |

### Series, run 46515339306

| # | Changes |
| --- | --- |
| 1 | bcachefs-iso: bcachefs module (gains bcachefs-linux-7.4.patch), modules tree, initrd, toplevel, image.  Its system path, and everything of galago and router, bcachefs module included, stay the same |
| 2 | galago, router, bcachefs-iso: `main.conf` of iwd and the restart trigger of `iwd.service`, so etc, system units, and toplevel; vmWithDisko of galago and router; the image.  System paths and diskoScript stay the same |
| 3 | nothing but the source of the treefmt check |
| 4 | galago and router: system path (neovim listed once instead of twice, the same store path; `/share/nvim` no longer linked), dbus-1, dbus-broker and polkit restart triggers, user environment, user units, toplevel, vmWithDisko.  bcachefs-iso stays the same |
| 5 | nothing but the source of the treefmt check |
| 6 | bcachefs-iso only: system path (bcachefs-tools listed once instead of twice, the same store path), etc, system units, toplevel, image |
| 7 | nothing but the source of the treefmt check; diskoScript the same |
| 8 | nothing but the source of the treefmt check; iris and lexi the same on macOS |

openwrt, the formatters, and `checks.aarch64-darwin.lexi` stay the same at
every commit, and the evaluation warnings are the same before and after
each.

### Builds, run 46511041679

- `configReport`: `main.conf` of galago and router goes from `[General]`,
  `[IPv6]`, and `[Settings]` to `[General] AddressRandomization=once`, that
  of bcachefs-iso to `[DriverQuirks] DefaultInterface=?*`.  The bcachefs
  module of galago and router keeps its derivation, `r6b0x2j0...`, and the
  store path of the patch, `aylfza89...-bcachefs-linux-7.4.patch`, which
  bcachefs-iso now takes as well.  router's overlays go from 2 to 0, its
  Emacs stays `emacs-31.1`, and galago's stays the same `emacs-git`.
  bcachefs-iso keeps openssh (with `PermitRootLogin=yes`), git, and iwd,
  and lists bcachefs-tools once.  The snapper configuration of galago and
  router renders the same `/etc/snapper/configs/home`.
- `systemPathCompare`: router's system path loses `share/nvim` and
  `share/nvim/runtime`, a link to neovim-0.12.6's runtime, and keeps every
  other file and link, `bin/nvim` included; bcachefs-iso's holds the same
  files and links.

### Virtual machines, run 46515712890

- router (`vmWithDisko`, 7.4.0-rc4): `/`, `/nix`, `/home`, and
  `/gnu/store` mounted from the bcachefs subvolumes; iwd, tailscaled
  (logged out), makima (reading the PS/2 and virtio keyboards), and dhcpcd
  running; no failed units; the bcachefs module has vermagic `7.4.0-rc4`;
  `main.conf` holds `AddressRandomization=once` alone; snapper has the
  home configuration, its timeline and cleanup timers are active, and
  `snapper -c home create` made a snapshot.
- bcachefs-iso (7.3.6): sshd, NetworkManager, and iwd running; git,
  bcachefs, nvim, tmux, and disko installed; `modprobe bcachefs` loads the
  patched module (vermagic `7.3.6`), and a bcachefs filesystem on a loop
  device was formatted, mounted, written, and unmounted.  The only failed
  unit is `register-nix-paths.service`, which needs the registration file
  of a real ISO.

## Notes

- nixfmt writes an attribute set after `//` on lines of its own, even a
  one-line one such as `{ broken = false; }`.
- A probe with `StandardOutput=tty` and `TTYPath=/dev/ttyS0` reached
  nothing in the serial log of `-nographic`, next to the serial getty.
  `/tmp/shared` of `qemu-vm.nix` is `$SHARED_DIR` on the host, so a
  report written there survives the shutdown.
- QEMU keeps its monitor on standard input under `-nographic`; `run.sh`
  gives it `< <(sleep 3600)`.
- The router job of run 46515712890 took 9 minutes, its build of
  `vmWithDisko` included, and the guest reached its probe about a minute
  after it started; the build job of run 46511041679 took 21 minutes for
  everything above, with the kernels from the binary caches.
