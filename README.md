<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake refactor2/darwin: nine darwin and workstation commits on e2503c4, and a build of iris on macOS

This session checks the branch refactor2/darwin of
[gitlab.com/yiyuz/flake](https://gitlab.com/yiyuz/flake), nine commits on
master e2503c4 that clean up the modules of the Macs and of the
workstation:

| # | Final commit | Tree | Subject |
| --- | --- | --- | --- |
| 1 | ecc7641 | 4b8dd7f | nix: trust the admin group on darwin |
| 2 | 8ce714a | c29c814 | darwin: drop the commented nixos-facter |
| 3 | 685c060 | e96e2d9 | typesetting: install lilypond and pandoc on the Macs as well |
| 4 | f101132 | 9442c6b | workstation: move sshfs to the NixOS machines |
| 5 | 5d24a27 | 9442ff6 | darwin: stop linking /Applications into the system path |
| 6 | 81f67db | 96a0b35 | workstation: drop the settings that restate their defaults |
| 7 | f0b6a1c | fb65dbb | homebrew: drop the empty masApps |
| 8 | ff78a1f | aa311db | homebrew: take the bin directory on the system path from the prefix |
| 9 | e93b6c7 | 8f55f6d | darwin: install trippy from nixpkgs |

The runs tested the commits 6f3c240 through 12687e6, which have the same
trees; the commits were then reworded to state what the runs showed, and
`flake-check/series` holds the reworded patches.

## How

The harness is that of `flake/2026-11-30-group8-disko` (`flake-check/`,
`.github/workflows/flake-check.yml` and `flake-series.yml`), with these
changes:

- `flake-check/base` is e2503c4, with no `base.patch` and no `flake.patch`,
  and `flake-check/flake-check-at` runs `nix flake check` at commit 9.
- `flake-check/build` lists nothing, and `galago-disko/` is gone.
- `darwin-build/build.sh`, run by `.github/workflows/flake-darwin-build.yml`
  on `macos-latest` whenever `darwin-build/` changes, clones e2503c4,
  applies every patch of `flake-check/series` with `git am`, and builds
  what `darwin-build/targets` lists with `nix build --impure`, through
  cachix/install-nix-action@master and the substituters of the nixConfig
  of the flake.  It records the dry run, checks the built system for what
  the series changes, and asks cache.nixos.org for the changed packages.

All runs used `ubuntu-latest`, and `macos-latest` (macOS 26.7.2 arm64,
Nix 2.36.0) for the Darwin configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46510673892 | Series of the nine commits, each against the commits before it.  Every commit passes the treefmt check, `nix fmt` changes nothing twice, nixfmt and deadnix report nothing, statix reports 7 lines in both the base and the candidate, and `nix flake check --impure --all-systems --keep-going` passed at commit 9.  Commit 1 changes only the nix.conf of iris and lexi, whose trusted-users go from `root root @wheel` to `root root @admin`.  Commit 3 adds lilypond-2.27.5 and pandoc-cli-3.11 to the system-path and system-applications of iris and lexi, and reorders the system-path of galago and router with the same set of outputs, which changes their toplevel and vmWithDisko.  Commit 4 removes sshfs-fuse-3.7.7 from the system-path and system-applications of iris and lexi, and reorders the system-path of galago and router in the same way.  Commit 5 removes `/Applications` from the pathsToLink of the system-path of iris and lexi, and leaves their system-applications the same.  Commit 9 adds trippy-0.13.0 to the system-path and system-applications of iris and lexi.  Commits 2, 6, 7, and 8 leave every target the same, and no commit changes a diskoScript, bcachefs-iso, or openwrt.  The macOS job of commit 4 failed at first to upload its results with ENOTFOUND, after its evaluation had passed, and passed on its rerun |
| 46510673882 | Build of `darwinConfigurations.iris.system` at 12687e6 (tree 8f55f6d) on macOS: built in 14 minutes, 105 derivations built and 2073 paths fetched, closure 25.5 GiB.  lilypond-2.27.5 (the output of Hydra build 354536736), pandoc-cli-3.11, and trippy-0.13.0 all came from cache.nixos.org.  `trip 0.13.0`, `GNU LilyPond 2.27.5`, and `pandoc 3.11` run; sw/bin has no sshfs, sw has no Applications, and `/run/current-system/Applications` still holds the seven apps; nix.conf has `trusted-users = root root @admin`; and the PATH of set-environment starts with `/opt/homebrew/bin` |

## Notes

- nix-darwin adds `root` to trusted-users on its own, so nix.conf lists it
  twice, as it did before with `@wheel`.
- The 105 derivations built locally are the configuration files, launchd
  plists, and environments of the system, the Lisp systems of
  mac-app-util, and wrappers such as those of Thunderbird, claude-code,
  and opencode; none is a package that the series adds.
