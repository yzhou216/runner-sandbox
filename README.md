<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake group 8: disko pull requests through patched.nix, and galago's encrypted install

This session checks group 8 of [yzhou216/flake](https://github.com/yzhou216/flake),
rebased onto master 3141a24, and the encrypted layout of galago on top of it:

1. `aaccc27 flake: apply the bcachefs pull requests of disko in patched.nix`,
   which applies nix-community/disko#1316 and nix-community/disko#1317 at
   their current heads through `applyPullRequests` of patched.nix, without
   pinned commits or hashes, and takes the disko module of the NixOS
   machines from the patched tree.
2. `8bc967c disko: drop the label of the bcachefs device`.
3. `galago: encrypt the disk with bcachefs and swap with a random key`, on
   the branch galago/bcachefs-encryption, tested as 4f1f781 and since
   reworded to cite the run below as fd61ca8, with the same tree 9a673ff.

The harnesses are those of `flake/2026-11-29-squash-groups-4-6`
(`flake-check/`, `.github/workflows/flake-check.yml` and
`flake-series.yml`) and `flake/2026-11-27-galago-disko` (`galago-disko/`,
`.github/workflows/galago-disko.yml`), with these changes:

- `flake-check/base` is 3141a24, `flake-check/flake-check-at` runs
  `nix flake check` at commits 2 and 3, and there is no `base.patch`.
- `flake-check/build.nix` has `diskoPatched`, which builds `disko-patched`
  of the candidate's patched.nix, greps it for the lines of both pull
  requests, and reports `diff -ru` against the disko input.
- `galago-disko/` installs 3141a24 with the three commits, checks the
  subvolumes that the layout gained since and that the bcachefs device has
  no label, and expects background compression to be unset, as the flake
  has left it since 7a7afc4.  galago.nix no longer clears the kernel
  patches, which the flake no longer has.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46340213773 | Series of the three commits.  Commit 1 leaves every derivation of galago, router, bcachefs-iso, openwrt, iris, and lexi the same, toplevel, diskoScript, and vmWithDisko included; only the treefmt check changes, with the source.  Commit 2 changes the diskoScript and vmWithDisko of galago and router, only in the label of the bcachefs device, and leaves their toplevel the same.  Commit 3 changes the toplevel, diskoScript, and vmWithDisko of galago only; its diskoScript now holds the `findmnt` fallback of #1316.  Every commit passes the treefmt check, `nix fmt` changes nothing twice, and `nix flake check --impure --all-systems --keep-going` passed at commits 2 and 3.  No nixpkgs-patched noise showed in this run |
| 46340262362 | `[build]` of `diskoPatched` at refactor/group8: the patched tree builds, and differs from the disko input exactly by both pull request diffs, example and test included, plus `bcachefs_filesystem.nix.orig` and `tests/bcachefs.nix.orig`, the backups that GNU patch leaves where it applies a hunk with fuzz or offset.  Its evaluation of 3141a24 against refactor/group8 matches commits 1 and 2 of the series combined |
| 46340238697 | VM install of galago/bcachefs-encryption: nixos-anywhere installed it, `bcachefs format` ran without `--label`, and galago booted with one passphrase prompt; 28 of 29 checks passed, the other expecting the background compression of the old layout |
| 46345599922 | Same, with that check corrected: all 29 checks passed, with one prompt for `/`, the device label reported as `none`, and swap on dm-crypt with a random key.  The stock unlock units of NixOS asked for the passphrase 3 times |

## Notes

- The diffs of both pull requests apply to the disko that the flake pins,
  6747342, the head of nix-community/disko#1277: the three lib hunks of
  #1316 with fuzz 1, since disko master has renamed `rootMountPoint` to
  `globals.rootMountPoint` in their context, and the test hunk of #1317
  with an offset after #1316.  nixpkgs's `patchPhase` runs plain
  `patch -p1`, which accepts that fuzz.
