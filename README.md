<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: the integrated refactor series

This branch tests the series that combines the results of twelve refactor
sessions of [yzhou216/flake](https://github.com/yzhou216/flake): 47 commits
on top of master at 1dd2043, picked from the branches `refactor/<area>` in
this order and evaluated with the harness of
`flake/2026-11-28-refactor-harness` (see `flake-check/` and the workflows).
Nothing was built or evaluated outside GitHub's runners.

`flake-check/targets` adds, to the targets of the harness, the disko VM
and images of galago and router, galago's `emacs-git`, the configuration
of the OpenWrt image (which evaluates while the image itself fails), the
two formatters, and the Darwin checks, which evaluate iris and lexi on
GNU/Linux.  The run of the whole series also compared
`checks.x86_64-linux.nixfmt`, which the series run leaves out because its
derivation contains the source of the flake and so changes with every
commit.

## Runs

| Run | What | Outcome |
| --- | --- | --- |
| 46166056606 | `submit-series.sh`: each commit against the commits before it, 47 jobs on `ubuntu-latest` and 25 on `macos-latest` | Every commit leaves every derivation the same, except those below.  The first attempt of commit 5 on GNU/Linux failed while cloning from GitLab (connection reset); attempt 2 reran it, with every target the same |
| 46166083730 | `submit.sh` with `[build]`: the whole series against the base, with nix-diff, lints, and builds of `checks.x86_64-linux.nixfmt` and router's `t3code.service` unit | As expected: galago and router change only through `t3code-themes.el`, galago's disko VM and images also through the image builder, lexi through the Darwin package list and the Brewfile, iris evaluates; both builds succeed |
| 46187151867 | `submit.sh` with `[pure] [no-darwin]`: the whole series evaluated without `--impure` | Every target of the candidate evaluates purely, to the same derivations as in 46166083730.  The impure base now resolves a newer Emacs master, so its galago differs further |

Lints of the whole series: nixfmt 1 line to 0, deadnix 14 to 0, statix 36
to 14.  The remaining statix lines are the two `{ ... }:` patterns of
machines/nixos/state-version.nix and systems/nixpkgs.nix, which the lint
session judged to be false positives.

## Series

Results of run 46166056606.  "Same" means every target is the same or
fails in both trees; `packages.x86_64-linux.openwrt` fails in both at
every commit, at a hash mismatch of the OpenWrt package index.  macOS jobs
run only for commits that touch what the Darwin configurations read.

| # | Commit | Subject | Source | GNU/Linux | macOS |
| --- | --- | --- | --- | --- | --- |
| 1 | 2330fc2 | flake: move the nixpkgs patching into patched.nix | flake-patching be75793 | same | same |
| 2 | 9690b0b | patched: list the commits of each pull request as data | flake-patching b45268f | same | same |
| 3 | 060745e | treewide: remove unused bindings | lint a00a749, without the fetchPrCommit part that 2 already removed | same | same |
| 4 | 5fd123d | flake: build galago and router with a shared mkNixos helper | flake-outputs 7ca3408 | same | same |
| 5 | f118089 | flake: build iris and lexi with a shared mkDarwin helper | flake-outputs dc38c72 | same | same |
| 6 | 2903ebd | openwrt: move the fritzbox 7412 configuration into machines/openwrt | flake-outputs 847995b | same | same |
| 7 | 6b5c776 | iris: accept the module arguments of nix-darwin | bug-hunt b58263a | same | iris: error to pp8chlw858z3 |
| 8 | 028a3a6 | shell: use stdenv.hostPlatform.isDarwin instead of stdenv.isDarwin | eval-warnings 3f0821e | same | same, warning gone |
| 9 | 860ca92 | darwin: take no module arguments in the state version | darwin 44ab235 | same | same |
| 10 | 2fec04d | flake: fetch nix-darwin and nix-homebrew from their current owners | darwin 8c6b795 | same | same |
| 11 | b70d9ac | lexi: explain why the nixbld group id is set | bug-hunt 85c4c94 | same | same |
| 12 | 5896b3d | scripts: switch to the iris configuration in darwin_setup.sh | bug-hunt 85f84e5 | same | not run |
| 13 | 9452c8e | scripts: match only the sip status line in darwin_setup.sh | bug-hunt fe8c766 | same | not run |
| 14 | 8d4e664 | scripts: pass the password to sudo verbatim in darwin_setup.sh | bug-hunt 0de62cd | same | not run |
| 15 | 8bf8e5a | scripts: run darwin-rebuild as root in darwin_setup.sh | bug-hunt a87eaa1 | same | not run |
| 16 | 977569b | systems: import the shared modules through one module | shared-systems 612096a | same | same |
| 17 | c431751 | shell: enable tmux for nixos and darwin alike | shared-systems 7d963f6 | same | same |
| 18 | 128435b | man: move the nixos-only dev documentation to nixos commons | shared-systems 664a1b6 | same | same |
| 19 | 510d529 | commons: merge the definitions of the t3code environment | commons-structure 861a07c | same | not run |
| 20 | b73c04a | commons: move the t3code service into t3code.nix | commons-structure dbf1b17 | same | not run |
| 21 | 55d147b | commons: move the emacs overlays into emacs.nix | commons-structure 6a13656 | same | not run |
| 22 | e8a59bb | commons: drop commented-out settings of the configuration.nix template | commons-structure 1b69ee1 | same | not run |
| 23 | e4f5165 | commons: drop settings that nixos sets by default | commons-structure 34f53b1 | same | not run |
| 24 | cefb8bc | commons: drop the networkmanager settings, which nothing enables | commons-structure 4d74c9f, with the comment of bug-hunt 514dc90 | same | not run |
| 25 | 5c980ce | commons: move networking, openssh, and tailscale into network.nix | commons-structure 235aba4 | same | not run |
| 26 | 0a6f517 | emacs: pin emacs-overlay as a flake input | purity 8512cc3, in emacs.nix | same | same |
| 27 | fb344c1 | emacs: pin emacs master as a flake input | purity e385f5d, in emacs.nix | same | same |
| 28 | 4226058 | flake: drop --impure from the build commands | purity d914b93 | same | same |
| 29 | 417af64 | tty: remove the unused profile | graphic 801472d | same | not run |
| 30 | 127bb08 | router: correct the notes on testing in a VM | machines-disko c4bb984, without the part that 28 already removed | same | same |
| 31 | e5ef46b | openwrt: explain the hash mismatches of the package feeds | machines-disko 76c5b90 | same | same |
| 32 | 78762bb | flake: update openwrt-imagebuilder for fresh feed hashes | machines-disko 79bcab8 | same; openwrt still fails | same |
| 33 | 1b1b92f | flake: add nixfmt-tree as the formatter | ci-checks 0e48e1e | both formatters: error to 3d6acg1d8ba8 and 52qgcxdg8ip8 | same |
| 34 | 02cc254 | flake: check the formatting of the nix files | ci-checks 797be54 | same | same |
| 35 | 0292a50 | flake: check the darwin configurations | ci-checks 2847fb7 | checks of iris and lexi: error to pp8chlw858z3 and iskkgcvkzcy9, as on macOS | same |
| 36 | 0f9dc26 | workflows: run nix flake check on each push | ci-checks 0fadd3d, without --impure | same | not run |
| 37 | 35bbecf | workflows: update the openwrt image builder before the check | ci-checks 9b3183e | same | not run |
| 38 | 8d5a091 | workflows: build galago as locked on push, and with updated inputs daily | ci-checks 0029854, with the header saying every input is pinned | same | not run |
| 39 | 368b4c9 | workflows: cancel a superseded galago build | ci-checks 3811cf6 | same | not run |
| 40 | 8d6c156 | workflows: time out the galago build before the job limit | ci-checks 64ed98e | same | not run |
| 41 | e692da4 | workflows: substitute from the caches of flake.nix in the galago build | ci-checks 6f10ce5 | same | not run |
| 42 | 75c7443 | workflows: install upstream nix in the galago build | ci-checks 90f8c84 | same | not run |
| 43 | 408c59b | workflows: pin the actions of the galago build to commits | ci-checks 8d647f9 | same | not run |
| 44 | b111222 | darwin: drop nix-init, which dev.nix installs | shared-systems aaee1ea | checks of iris and lexi change as on macOS | iris pp8chlw858z3 to l3dlpa5yag9q, lexi iskkgcvkzcy9 to a64ir8dbwz8s: system-path and system-applications only |
| 45 | 662568c | darwin: drop the no_quarantine cask argument | eval-warnings 20db6d7 | checks of iris and lexi change as on macOS | iris to pgs2bkjkp2db, lexi to 92rdqm3p379n: the Brewfile and what refers to it |
| 46 | 7545189 | disko: move the bcachefs image builder workaround into the layout | machines-disko b916c66 | galago vmWithDisko and diskoImages change: the image builder's kernel becomes linux-6.18.65 with kernel-modules-with-bcachefs, as router's | not run |
| 47 | aaa6e9b | t3code: export the themes with the modus themes of emacs 31 | bug-hunt e8692e2 | galago 379jfljdw04f to 1q5lf2rirksr and router n2i3xv4pyjrm to pq3laf5y4lcs, through `t3code-themes.el` only, and their disko VMs and images with them | not run |

Not picked: commons-structure ebc15ec ("commons: ignore the argument of
the locale function"), since commit 3 makes the same change, and the
commits that the integration plan listed as duplicates or superseded.

## Notes

- The candidate hashes of commit 47 equal those that the bug-hunt session
  measured for that commit alone on master, so the 46 commits before it
  leave galago and router unchanged.
- Commits 26 and 27 compare the impure fetches of the base with the
  locked inputs.  They are the same because emacs-overlay (0a34f1e) and
  Emacs master (f55a12f) had not moved since they were locked.  Both moved
  around 17:14 UTC, after these runs; this does not affect the series,
  whose later commits are all pure.
- openwrt-imagebuilder published ed87745 at 16:59 UTC, after the runs.
  Commit 32 still locks 8cae777, whose index hashes OpenWrt had already
  outdated, so the image fails in both trees.  Redo commit 32 with
  `nix flake update openwrt-imagebuilder` right before building.
