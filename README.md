<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: cleanup of the bcachefs image builder

This branch tests three commits to
[yzhou216/flake](https://github.com/yzhou216/flake) on top of the
integrated refactor series, which `flake-check/base.patch` applies to both
trees and which ends at 972d323 (`flake-check/patch-from`).  All three touch
only `disko/bcachefs-image-builder.nix`, the module of the shared bcachefs
layout that adds the out-of-tree bcachefs module to the kernel of the disko
image builder:

1. `disko: let machines override the kernel of the image builder` sets
   `disko.imageBuilder.kernelPackages` with `lib.mkDefault`.
2. `disko: explain why the image builder boots the default kernel` adds a
   comment paragraph on why the builder boots `pkgs.linuxPackages` rather
   than the release candidate in `boot.kernelPackages`.
3. `disko: merge the bcachefs module with aggregateModules` replaces the
   hand-written `buildEnv` with a `depmod` postBuild by
   `pkgs.aggregateModules`.

The flake's other targets are joined in `flake-check/targets` by the module
tree of the image builder (`config.disko.imageBuilder.kernelPackages.kernel.modules`),
`diskoImages`, and `vmWithDisko` of router and galago.  `flake-check/build`
lists the module tree of router.  The Darwin configurations read nothing
under `disko/`, so every run skips macOS.

## Runs

| Run | Commits | Outcome |
| --- | --- | --- |
| 46192836710 | 1 and 2 (e935ec3, and 64b2212, which has the tree of 483ff37 under an earlier message) | Every derivation the same on GNU/Linux, the image builder targets included; `packages.x86_64-linux.openwrt` fails in both trees, as on the base.  nixfmt and deadnix find nothing in either tree, statix 21 lines in both |
| 46192872947 | 1, 2, and 3 (final: e935ec3, 483ff37, 7f0ac22) | Only the image builder changes: its module tree goes from `kernel-modules-with-bcachefs` to the `kernel-modules` of `aggregateModules`, the same for router and galago, and `diskoImages` and `vmWithDisko` of both change through the initrd of the builder VM alone.  The systems, disko scripts, and ISO stay the same.  The build job builds the new module tree from `linux-6.18.65-modules` and `bcachefs-6.18.65-1.39.7`, both substituted from cache.nixos.org.  Lints as in the run before |
