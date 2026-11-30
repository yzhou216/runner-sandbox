<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake groups 7 and 8 on disko master: the series, the tip against master, and galago's encrypted install

This session checks refactor/integration-9 of
[yzhou216/flake](https://github.com/yzhou216/flake), on master 3141a24,
and galago/bcachefs-encryption on top of it:

1. `5a67515 graphic: move the services of a graphical session out of tty`
2. `6af249c tty: keep the graphics stack off on headless machines`
3. `4ad734d flake: follow the master branch of disko`, which moves the
   disko input from 6747342, the head of nix-community/disko#1277, to
   disko master, 44761d4, and locks disko only.
4. `a330562 flake: apply the bcachefs pull requests of disko in patched.nix`
5. `04194a9 disko: drop the label of the bcachefs device`
6. `galago: encrypt the disk with bcachefs and swap with a random key`,
   tested as 845b7d1 and since reworded to cite run 46354854502 below,
   with the same tree.

Group 7 first had a third commit, e867846, which left a TODO above keyd;
it was dropped, and the runs before that are kept below as superseded.

The harnesses are those of `flake/2026-11-30-group8-disko`, with these
changes:

- `flake-check/targets` adds the `diskoImages` and `diskoImagesScript`
  of galago and router, the image builder of disko that
  modules/nixos/disko/image-builder.nix sets up.
- `flake-check/flake-check-at` runs `nix flake check` at commits 3, 5,
  and 6, and there is no `base.patch`.
- `galago-disko/flake.patch` holds the six commits.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46351602620 | The disko move alone on 3141a24, `[no-darwin]`: `nix flake lock` changed only the disko node, to 44761d4, and its flake.lock.new went into commit 3.  Same derivations as commit 3 of 46354823278 |
| 46354791190 | Tip 04194a9 against master, `[build]`: iris and lexi the same on macOS; galago's toplevel the same, router's changed by group 7; the diskoScript, vmWithDisko, diskoImages, and diskoImagesScript of both changed.  `@diskoPatched` built: #1316 applied without fuzz or offset, and #1317 without fuzz, its test hunk at an offset of 7 lines after #1316; the patched tree differs from disko master by both diffs and `tests/bcachefs.nix.orig` only |
| 46354823278 | Series of the six commits.  Every commit evaluates, passes the treefmt check, and is left unchanged by `nix fmt` twice; `nix flake check --impure --all-systems --keep-going` passed at commits 3, 5, and 6.  Commits 1 and 2 change router only.  Commit 3 leaves every toplevel, the ISO, openwrt, iris, and lexi the same, and changes the diskoScript, vmWithDisko, diskoImages, and diskoImagesScript of galago and router.  Commit 4 changes nothing but the treefmt check.  Commit 5 changes the disko outputs of both, not their toplevel.  Commit 6 changes galago only.  No nixpkgs-patched noise showed |
| 46354854502 | VM install of galago at 845b7d1: nixos-anywhere ran `bcachefs format --uuid=... --compression=zstd --encrypted <device>`, options before the device and no `--label`; galago booted with one passphrase prompt, and all 29 checks passed.  The stock unlock units of NixOS asked 4 times |
| 46352592895 | Superseded, with e867846: tip against master, same derivations as 46354791190 |
| 46352614288 | Superseded, with e867846: series of seven commits, same derivations at each disko and galago commit as 46354823278, and the TODO commit changed nothing |
| 46352648604 | Superseded, with e867846: VM install, cancelled |

## Notes

- Commit 3 against its parent: the diskoImages of both machines differ
  only in `disko-destroy-format-mount`, so the kernel, the module tree
  with bcachefs, and the system that the image builder installs are the
  same with #1301 as with #1277.  The diskoScript passes the devices to
  `bcachefs format` after the options (disko#1270) and gains blank lines
  in the gpt mount part (disko#1281).  The fstab of the vmWithDisko
  system lists the swap partition once instead of twice (disko#1300).
- The new image builder targets also change at commits 1, 2, 5, and 6,
  with router's system, the format script, and galago's layout.
