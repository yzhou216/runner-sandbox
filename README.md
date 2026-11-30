<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: bcachefs module of galago and router on Linux 7.4-rc4 and 7.4-rc5 with a local patch, locked and updated inputs

This session checks one commit of [yiyuz/flake](https://gitlab.com/yiyuz/flake)
on top of master, 9e80731:

- 5d0db5b `tty: patch the bcachefs module for linux 7.4`, which sets
  `boot.bcachefs.modulePackage` in `modules/nixos/tty/boot.nix` to the
  module of bcachefs-tools 1.39.7 for `linuxPackages_testing`, with
  `modules/nixos/tty/bcachefs-linux-7.4.patch` (the `const struct
  mnt_idmap` of Linux 7.4) after the compat-6.18.64 and compat-7.3.6
  patches of nixpkgs.

On master, the cache warmer of the flake (yzhou216/flake run 46336723393)
fails at `bcachefs-7.4-rc5-1.39.7` with
`src/fs/bcachefs/fs/xattr.c:614:19: error: initialization of 'int (*)(const
struct xattr_handler *, const struct mnt_idmap *, ...`.

## Harness

- `flake-check/`: the harness of `flake/2026-11-30-tty-makima`, with the
  base at 9e80731, the series holding the one commit, no `base.patch`,
  `flake-check-at` running `nix flake check` at commit 1, and `targets`
  comparing the bcachefs module, `system.modulesTree`, and
  `system.build.initialRamdisk` of galago and router.
- `.github/workflows/flake-bcachefs-7-4.yml` and `bcachefs-7-4/build.sh`:
  for the inputs of flake.lock and again after `nix flake update`, as the
  cache warmer does, it builds with `--impure` the bcachefs module, the
  kernel modules (`system.modulesTree`), and the initrd of galago and
  router, and router's `system.build.toplevel`.  It then checks the
  vermagic of `bcachefs.ko.xz`, its line in `modules.dep`, its symbols
  with `depmod -e` against the kernel's `System.map`, and that the initrd
  holds it.  `bcachefs-7-4/initrd-main.py` skips the uncompressed
  microcode archive at the start of galago's initrd before listing it.

All runs used `ubuntu-latest`.

## Results

| Run | Outcome |
| --- | --- |
| 46396257599 | Series: commit 1 evaluates; the bcachefs module, modules tree, initrd, toplevel, vmWithDisko, diskoImages, and diskoImagesScript of galago and router change, through the module alone (`+ bcachefs-linux-7.4.patch`); diskoScript, bcachefs-iso, openwrt, the formatters, and lexi stay the same.  The treefmt check passed, `nix fmt` changed 0 files twice, and `nix flake check --impure --all-systems --keep-going` passed.  No macOS job, since the commit touches nothing that the Darwin configurations read |
| 46396257683 | The same commit as flake.patch, GNU/Linux only: the same table |
| 46396257750 | Builds: every target built for both input sets; the jobs failed in two checks of build.sh itself, which took `bcachefs.ko.cer` for the module and stopped listing galago's initrd at its microcode archive |
| 46398183197 | Cancelled, superseded |
| 46398300615 | Builds and checks passed for both input sets, below |

### Run 46398300615

| Inputs | nixpkgs | Kernel | Module | Builds |
| --- | --- | --- | --- | --- |
| locked | 7387b85 (2026-11-27) | 7.4-rc4 (7.4.0-rc4) | `vz6fd98d...-bcachefs-7.4-rc4-1.39.7` | module, modules tree, and initrd of galago and router; router's toplevel `q824rs3h...` |
| updated | c1e61a3 (2026-11-30) | 7.4-rc5 (7.4.0-rc5) | `g7766b5j...-bcachefs-7.4-rc5-1.39.7` | the same; router's toplevel `r52db822...` |

- The patches of the module are compat-6.18.64.patch, compat-7.3.6.patch,
  and bcachefs-linux-7.4.patch, for both machines and input sets.
- The kernel came from a binary cache in every job; only the module, the
  system76 modules of galago, and what depends on them were built.
- `bcachefs.ko.xz` has vermagic `7.4.0-rc4 SMP preempt mod_unload` and
  `7.4.0-rc5 SMP preempt mod_unload`, depends on libchacha, libpoly1305,
  lz4hc_compress, raid6_pq, and xor in `modules.dep`, has no unknown
  symbols, and is in the initrd of both machines.
- Run 46396257750 had updated to nixpkgs a69c1c2 and built the same
  module, modules trees, and initrds as c1e61a3.
- The module and galago's initrd built with the locked inputs,
  `vz6fd98d...` and `vjz623w5...`, are the store paths that galago
  booted with, as `/run/booted-system` shows there.
