<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake refactor2: 27 cleanup commits on master e2503c4, combined from three branches

This session checks the cleanup of [yzhou216/flake](https://github.com/yzhou216/flake)
that three branches made on top of master e2503c4, combined into one series
in this order:

1. `66c2464 flake: take the facter module from nixpkgs`
1. `4b5f653 flake: give the patched systems the version of their nixpkgs`
1. `c5a000e flake: stop passing the inputs to the NixOS modules`
1. `377e65f treefmt: drop the exclude of the old report directory`
1. `32228e4 flake: let openwrt-imagebuilder follow nixpkgs`
1. `af9b1df flake: drop mac-app-util`
1. `649f29f flake: stop setting up the Intel prefix of Homebrew`
1. `3b95454 bcachefs-iso: patch the bcachefs module for linux 7.4 as well`
1. `db69ff9 nixos: drop the per-network keys from the main.conf of iwd`
1. `21f48cb graphic: move the emacs overlays out of tty`
1. `5ddcad9 tty: drop programs.neovim, which adds nothing to the neovim package`
1. `33788d0 disko: move the snapper configuration next to the subvolumes`
1. `5b6bae8 bcachefs-iso: drop the settings that the installer profiles set`
1. `2b7d435 disko: drop the partition names that default to their attributes`
1. `58295d1 workstation: enable tailscale on both platforms from one place`
1. `698b136 nix: trust the admin group on darwin`
1. `1741313 darwin: drop the commented nixos-facter`
1. `01be410 typesetting: install lilypond and pandoc on the Macs as well`
1. `9f04737 workstation: move sshfs to the NixOS machines`
1. `2e5fe36 darwin: stop linking /Applications into the system path`
1. `cbc44f8 workstation: drop the settings that restate their defaults`
1. `58192a0 homebrew: drop the empty masApps`
1. `f15d0ef homebrew: take the bin directory on the system path from the prefix`
1. `ac16a2e darwin: install trippy from nixpkgs`
1. `def5ca6 treewide: name the package overrides among the reasons for --impure`
1. `ea19324 workflows: build galago at minute 17 of every hour`
1. `2509dfe scripts: stop darwin_setup.sh on unset variables and failed pipelines`

The branches were tested on their own in `flake/2026-11-30-refactor2-plumbing`,
`flake/2026-11-30-refactor2-nixos`, and `flake/2026-11-30-refactor2-darwin`.
This branch takes `flake-check/` and the two flake workflows from the
plumbing branch, which adds `flake-check/values` and the `[build-darwin]`
job, and `refactor2-vm/` with its workflow from the nixos branch.
`flake-check/base` is e2503c4, there is no `base.patch`, and
`flake-check/flake-check-at` runs `nix flake check --impure --all-systems
--keep-going` at commit 27 and for `flake.patch`, which is the whole series
as one diff.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46528674830 | Series of the 27 commits, each evaluated against the commits before it.  Every commit passes the treefmt check, `nix fmt` changes nothing twice, and `nix flake check` passed at commit 27.  The derivations that change match each commit message: none at commits 3, 5, 10, 12, 14, 15, 17, 21 to 23, and 25 to 27 apart from the treefmt check; only the formatters at 4; galago and router toplevel and vmWithDisko at 2 (version strings), 9 (iwd main.conf), 11 (neovim), 18, and 19 (package order); only bcachefs-iso at 8 and 13, and at 9 as well; iris and lexi at 6, 7, 16, 18, 19, 20, and 24; `hardware.facter.enable` turns true at 1 with every compared facter setting the same; openwrt stays the same throughout |
| 46528674709 | `flake.patch` of the whole series: evaluation on Linux and macOS, and builds of router's toplevel (nixos-system-router-27.05.20261127.7387b85), `packages.x86_64-linux.bcachefs-iso`, and `darwinConfigurations.iris.system` (darwin-system-26.11.594c680) |
| 46528674852 | VM boots of the whole series.  router's vmWithDisko on 7.4.0-rc4: no failed units; iwd, tailscaled, makima, and dhcpcd running; main.conf holds only AddressRandomization; snapper's home config exists and makes a snapshot.  bcachefs-iso's configuration on 7.3.6: the patched bcachefs module loads and formats a filesystem; sshd, NetworkManager, and iwd running; the only failed unit is register-nix-paths.service, which needs a real ISO |

The commit messages were reworded once after the runs, in commit 20 only,
with every tree unchanged.

## Follow-up commits on master 2509dfe

Six more commits, all on master since: plain vim on both platforms, nh's
garbage collection on the Macs, git-lfs on darwin, cask upgrades on
activation, an 80G disk image for the bcachefs layout, and dropping
trippy from darwin.  `flake-check/run.sh` here also tolerates a run with
no evaluation messages, where grep used to fail the job under pipefail.

| Run | Outcome |
| --- | --- |
| 46541831371 | First five commits as one patch: Linux evaluation and `nix flake check` passed, and `darwinConfigurations.iris.system` built; the darwin evaluation failed on the grep of the harness |
| 46541831462 | VM boot of router's vmWithDisko from the 80G image: passed |
| 46558262265 | Series of the six commits: formatting clean at each, iris and lexi evaluate at each, `nix flake check` passed at commit 6, and the changed derivations match each commit message |

## galapagos

Two commits on 5ea8323 that add `darwinConfigurations.galapagos`, a
MacBook Air M1 for the user yiyu, and make darwin_setup.sh change the
shell of the configuration's primary user.

| Run | Outcome |
| --- | --- |
| 46657705165 | Series: commit 1 changes only the treefmt check, commit 2 adds galapagos and leaves iris and lexi the same; `nix flake check` passed |
| 46657705296 | `darwinConfigurations.galapagos.system` built on macos-latest as /nix/store/n8gqadpwli0hnl7xs1gznkrmhkr8ilg8-darwin-system-26.11.594c680, the same store path that darwin_setup.sh then installed on the MacBook Air itself |

## scrollreversed

One commit on 3ba2baa that runs scrollreversed from its nix-darwin
module in place of the Scroll Reverser cask.

| Run | Outcome |
| --- | --- |
| 46771511703 | Linux targets the same, `nix flake check` passed, and nix flake lock added scrollreversed, its flake-parts, and rust-overlay; the Macs change in the Brewfile and the new agent, and `darwinConfigurations.galapagos.system` built on macos-latest as /nix/store/dbxlk3375203z099qvg83flaq2mm0cvz-darwin-system-26.11.594c680, the same store path that darwin-rebuild then switched the MacBook Air to |
