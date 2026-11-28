<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: the integrated refactor series

This branch tests the series that combines the results of twelve refactor
sessions of [yzhou216/flake](https://github.com/yzhou216/flake): 45 commits
on top of master at 1dd2043, picked from the branches `refactor/<area>` in
this order and evaluated with the harness of
`flake/2026-11-28-refactor-harness` (see `flake-check/` and the workflows).
Nothing was built or evaluated outside GitHub's runners.

`flake-check/targets` adds, to the targets of the harness, the disko VM
and images of galago and router, galago's `emacs-git`, the configuration
of the OpenWrt image (which evaluates while the image itself fails), the
two formatters, and the Darwin checks, which evaluate iris and lexi on
GNU/Linux.  The runs of the whole series also compare
`checks.x86_64-linux.nixfmt`, which the series run leaves out because its
derivation contains the source of the flake and so changes with every
commit.

## Revision after review

The first version had 47 commits and was tested in runs 46166056606,
46166083730 and 46187151867.  This version differs from it as follows.

- Dropped darwin 44ab235 ("darwin: take no module arguments in the state
  version").  The lint session keeps `{ ... }:` in every module that takes
  no arguments, and the commit changed one of the three such modules
  against that decision.
- Dropped machines-disko 79bcab8 ("flake: update openwrt-imagebuilder for
  fresh feed hashes").  Its lock was stale before the first run: OpenWrt
  had already outdated the index hashes of 8cae777.  Commit 35 updates the
  input before each check, and the comment of commit 30 says to update it
  before building, so the committed lock is that of November 26 again, and
  the message of commit 35 says "the committed lock of November 26", as in
  ci-checks 9b3183e.
- Commit 13 reads the password with `IFS= read -rs`, so that leading and
  trailing blanks reach sudo too, and the prompt before the poweroff with
  `read -rp`, as darwin 79da6cd did.
- Commit 25 makes the `nixpkgs-stable` input of emacs-overlay follow
  nixpkgs as well, which removes a second nixpkgs (nixos-26.05) from
  flake.lock.  At every commit, `nix flake lock` leaves flake.lock as
  committed.
- The doc comments of commits 2, 4 and 5 are full sentences, and the
  comment on the galago build in commit 27 ends with a full stop instead
  of a semicolon.

`flake-check/run.sh` now expands its `--impure` flag so that the bash 3.2
of macOS accepts the empty array of a `[pure]` run under `set -u`.  Before
this fix, the macOS job of a `[pure]` run stopped before evaluating.

## Runs

| Run | What | Outcome |
| --- | --- | --- |
| 46189347620 | `submit-series.sh`: each commit against the commits before it, 45 jobs on `ubuntu-latest` and 23 on `macos-latest` | Every commit leaves every derivation the same, except those below |
| 46189447052 | `submit.sh` with `[build] [pure]`: the whole series against the base, the candidate evaluated without `--impure`, with nix-diff, lints, and a build of `checks.x86_64-linux.nixfmt` | GNU/Linux as expected, and the check builds.  The macOS job stopped at the empty array in `run.sh` |
| 46190290178 | The same `flake.patch` with `[pure]`, after the fix of `run.sh` | As expected on both platforms: every target of the candidate evaluates purely, except the OpenWrt image, which fails in both trees, and every candidate derivation equals that of the first version in 46166083730 and 46187151867 |

Lints of the whole series: nixfmt 1 line to 0, deadnix 14 to 0, statix 36
to 21.  The remaining statix lines are the `{ ... }:` patterns of
machines/nixos/state-version.nix, machines/darwin/state-version.nix and
systems/nixpkgs.nix, which the lint session judged to be false positives.
The only new evaluation message is nix-darwin's upstream warning on `vam`,
which appears because the Darwin checks evaluate on GNU/Linux.

## Series

Results of run 46189347620.  "Same" means every target is the same or
fails in both trees; `packages.x86_64-linux.openwrt` fails in both at
every commit, at a hash mismatch of the OpenWrt package index.  macOS jobs
run only for commits that touch what the Darwin configurations read.

| # | Commit | Subject | Source | GNU/Linux | macOS |
| --- | --- | --- | --- | --- | --- |
| 1 | 2330fc2 | flake: move the nixpkgs patching into patched.nix | flake-patching be75793 | same | same |
| 2 | ad1abda | patched: list the commits of each pull request as data | flake-patching b45268f, with doc comments as sentences | same | same |
| 3 | 40828b7 | treewide: remove unused bindings | lint a00a749, without the fetchPrCommit part that 2 already removed | same | same |
| 4 | 16a9335 | flake: build galago and router with a shared mkNixos helper | flake-outputs 7ca3408, with the doc comment as a sentence | same | same |
| 5 | b8a0d43 | flake: build iris and lexi with a shared mkDarwin helper | flake-outputs dc38c72, with the doc comment as a sentence | same | same |
| 6 | 2e3c983 | openwrt: move the fritzbox 7412 configuration into machines/openwrt | flake-outputs 847995b | same | same |
| 7 | 575a738 | iris: accept the module arguments of nix-darwin | bug-hunt b58263a | same | iris: error to pp8chlw858z3 |
| 8 | 3f665de | shell: use stdenv.hostPlatform.isDarwin instead of stdenv.isDarwin | eval-warnings 3f0821e | same | same, warning gone |
| 9 | d78c84d | flake: fetch nix-darwin and nix-homebrew from their current owners | darwin 8c6b795 | same | same |
| 10 | 5833fb0 | lexi: explain why the nixbld group id is set | bug-hunt 85c4c94 | same | same |
| 11 | 0838720 | scripts: switch to the iris configuration in darwin_setup.sh | bug-hunt 85f84e5 | same | not run |
| 12 | 2fa0127 | scripts: match only the sip status line in darwin_setup.sh | bug-hunt fe8c766 | same | not run |
| 13 | c697c90 | scripts: pass the password to sudo verbatim in darwin_setup.sh | bug-hunt 0de62cd, with `IFS=` and `read -rp` from darwin 79da6cd | same | not run |
| 14 | e605756 | scripts: run darwin-rebuild as root in darwin_setup.sh | bug-hunt a87eaa1 | same | not run |
| 15 | ea97c25 | systems: import the shared modules through one module | shared-systems 612096a | same | same |
| 16 | 5e0dc19 | shell: enable tmux for nixos and darwin alike | shared-systems 7d963f6 | same | same |
| 17 | 4ee677a | man: move the nixos-only dev documentation to nixos commons | shared-systems 664a1b6 | same | same |
| 18 | 545cc56 | commons: merge the definitions of the t3code environment | commons-structure 861a07c | same, statix 36 to 21 lines | not run |
| 19 | 80597cb | commons: move the t3code service into t3code.nix | commons-structure dbf1b17 | same | not run |
| 20 | 55c4ac7 | commons: move the emacs overlays into emacs.nix | commons-structure 6a13656 | same | not run |
| 21 | 1301478 | commons: drop commented-out settings of the configuration.nix template | commons-structure 1b69ee1 | same | not run |
| 22 | 48463aa | commons: drop settings that nixos sets by default | commons-structure 34f53b1 | same | not run |
| 23 | 821dd62 | commons: drop the networkmanager settings, which nothing enables | commons-structure 4d74c9f, with the comment of bug-hunt 514dc90 | same | not run |
| 24 | c111eac | commons: move networking, openssh, and tailscale into network.nix | commons-structure 235aba4 | same | not run |
| 25 | 09b260f | emacs: pin emacs-overlay as a flake input | purity 8512cc3, in emacs.nix, with nixpkgs-stable following nixpkgs | same | same |
| 26 | a46ae5d | emacs: pin emacs master as a flake input | purity e385f5d, in emacs.nix | galago and its `emacs-git`, VM and images: changed, through the source of `emacs-git` only (see below) | same |
| 27 | 0ddfb4b | flake: drop --impure from the build commands | purity d914b93 | same | same |
| 28 | 905b3b7 | tty: remove the unused profile | graphic 801472d | same | not run |
| 29 | ebdca63 | router: correct the notes on testing in a VM | machines-disko c4bb984, without the part that 27 already removed | same | same |
| 30 | a53635a | openwrt: explain the hash mismatches of the package feeds | machines-disko 76c5b90 | same | same |
| 31 | 7851801 | flake: add nixfmt-tree as the formatter | ci-checks 0e48e1e | both formatters: error to 3d6acg1d8ba8 and 52qgcxdg8ip8 | same |
| 32 | 7e41428 | flake: check the formatting of the nix files | ci-checks 797be54 | same | same |
| 33 | 2062209 | flake: check the darwin configurations | ci-checks 2847fb7 | checks of iris and lexi: error to pp8chlw858z3 and iskkgcvkzcy9, as on macOS | same |
| 34 | 0e1cd31 | workflows: run nix flake check on each push | ci-checks 0fadd3d, without --impure | same | not run |
| 35 | 18c5780 | workflows: update the openwrt image builder before the check | ci-checks 9b3183e | same | not run |
| 36 | eb35804 | workflows: build galago as locked on push, and with updated inputs daily | ci-checks 0029854, with the header saying every input is pinned | same | not run |
| 37 | c64473c | workflows: cancel a superseded galago build | ci-checks 3811cf6 | same | not run |
| 38 | ca86634 | workflows: time out the galago build before the job limit | ci-checks 64ed98e | same | not run |
| 39 | 0f939bd | workflows: substitute from the caches of flake.nix in the galago build | ci-checks 6f10ce5 | same | not run |
| 40 | 3f23489 | workflows: install upstream nix in the galago build | ci-checks 90f8c84 | same | not run |
| 41 | 7f34ba8 | workflows: pin the actions of the galago build to commits | ci-checks 8d647f9 | same | not run |
| 42 | 4c2ece9 | darwin: drop nix-init, which dev.nix installs | shared-systems aaee1ea | checks of iris and lexi change as on macOS | iris pp8chlw858z3 to l3dlpa5yag9q, lexi iskkgcvkzcy9 to a64ir8dbwz8s |
| 43 | 89ff804 | darwin: drop the no_quarantine cask argument | eval-warnings 20db6d7 | checks of iris and lexi change as on macOS | iris to pgs2bkjkp2db, lexi to 92rdqm3p379n |
| 44 | 5390aac | disko: move the bcachefs image builder workaround into the layout | machines-disko b916c66 | galago vmWithDisko and diskoImages: 2ay5vl4343g6 to dw8lsxj8w89x and sfmim7j009f4 to 8k9jqsfail0a | not run |
| 45 | 972d323 | t3code: export the themes with the modus themes of emacs 31 | bug-hunt e8692e2 | galago 379jfljdw04f to 1q5lf2rirksr and router n2i3xv4pyjrm to pq3laf5y4lcs, and their disko VMs and images with them | not run |

Not picked: commons-structure ebc15ec ("commons: ignore the argument of
the locale function"), since commit 3 makes the same change, the two
commits dropped in the revision above, and the commits that the
integration plan listed as duplicates or superseded.

## Notes

- Emacs master moved from f55a12f to caf462d at about 17:14 UTC, after
  the runs of the first version.  The trees before commit 26 fetch Emacs
  master impurely, so the base of commit 26 and the base of the whole
  series now build `emacs-git` from caf462d, while the series keeps the
  locked f55a12f.  nix-diff shows the source of `emacs-git` as the only
  such difference, and the candidate hashes of commit 26 (galago
  379jfljdw04f, `emacs-git` cm0bw0sk5kax) are those of the first version,
  so the series itself is unchanged.  For the same reason, galago differs
  from the base of the whole series through `emacs-git` as well as
  through `t3code-themes.el` and, in its VM and images, the image builder.
- The candidate hashes of commit 45 equal those that the bug-hunt session
  measured for that commit alone on master, so the 44 commits before it
  leave galago and router unchanged.
- emacs-overlay moved too, but commit 25 still compares the same, since
  emacs.nix overrides the source of `emacs-git` and nothing else of the
  overlay is used.
- `packages.x86_64-linux.openwrt` fails in both trees throughout, with
  the lock of November 26.  The first error is sometimes the index and
  sometimes the checksums of mips_24kc, so the error message can differ
  between the two trees of one job.
