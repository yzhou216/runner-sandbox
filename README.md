<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: treefmt for yzhou216/flake, and its commit series replayed on it

This session rebuilds group 4 of a commit series of the flake around
treefmt-nix, replays the rest of the series on top, and checks that every
commit evaluates to the same derivations as before and passes the treefmt
check.  The harness below is the one of `flake/2026-11-28-v6-graphic`, with
the treefmt check, `nix fmt` run twice, and `nix flake check` (at the
indexes in `flake-check/flake-check-at`) added to `flake-check/run.sh`, and
a comparison of the t3code themes of two trees in `flake-check/build.nix`.

All runs used `ubuntu-latest` and, for the Darwin configurations,
`macos-latest`.

- 46310059248: treefmt-nix locked on top of 269a993; the formatter did not
  evaluate, since `programs.shfmt.useEditorConfig` of treefmt-nix recurses
  into its own option.
- 46310669436: with shfmt left without options, `nix fmt` changes only
  t3code-themes.el at 269a993, and a second run changes nothing.
- 46311410104: the new series of 76 commits, each against its parent.  The
  treefmt check passes from commit 3 on, `nix fmt` changes nothing from
  commit 2 on, and `nix flake check --impure --all-systems --keep-going`
  passes at commits 5 and 76.
- 46311435334: the old series of 78 commits, 269a993..5dfd131, as the
  baseline.  Each of the 68 replayed commits changes the same machines as
  its old counterpart.
- 46314467506: the new tip against the old tip.  iris and lexi are the
  same, and galago and router differ only through the store path of
  t3code-themes.el in t3code-modus-themes.  The themes that both tips
  export, for galago and for router, are the same files.

## flake-check: derivations of the flake before and after a change

A harness for refactoring [yzhou216/flake](https://github.com/yzhou216/flake)
without building it.  `.github/workflows/flake-check.yml` clones the flake
from <https://gitlab.com/yiyuz/flake.git> at the commit in
`flake-check/base`, applies `flake-check/flake.patch` to a second copy, and
evaluates every attribute in `flake-check/targets` in both, at the same time
so that the impure fetches of the flake resolve alike.  The results list, for
each target, whether its derivation is the same, changed, or fails to
evaluate, then the evaluation warnings and errors that only one side prints,
the nixfmt, deadnix, and statix findings, and `nix-diff` of each changed
derivation.

- The Darwin configurations are evaluated on `macos-latest`, the rest on
  `ubuntu-latest`.
- A commit message with `[no-darwin]` skips the macOS job, one with `[pure]`
  evaluates the candidate without `--impure`, and one with `[build]` builds
  what `flake-check/build` lists, after `nothing-but-nix` frees disk space.
- `flake-check/base.patch`, if present, goes into both trees before the
  comparison, for testing on top of changes that are not in the
  repository yet.
- If the patch adds flake inputs, the job runs `nix flake lock` on the
  candidate and saves the new `flake.lock` as `flake.lock.new` in its
  artifact.

## Use

Branch off this branch, commit changes in a clone of the flake on top of the
base commit, and from a clone of this repository run:

```sh
flake-check/submit.sh <flake clone> "flake-check: <what the run tests>"
flake-check/wait.sh <run id>    # again until it prints the results
```

To check every commit of a series on its own, run
`flake-check/submit-series.sh <flake clone> "<message>"` instead: it writes
one patch per commit to `flake-check/series`, and
`.github/workflows/flake-series.yml` evaluates each commit against the
commits before it, one job per commit, on macOS too for commits that touch
what the Darwin configurations read; `wait.sh` then prints a table of what
each commit changes.

`submit.sh` writes the diff of the clone against the base to
`flake-check/flake.patch`, commits and pushes it, and prints the run ID;
`wait.sh` waits up to eight minutes per call, then prints `results.md` of
each job and extracts the artifacts.

## Baseline

The flake's master at 1dd2043, with no patch:

| Run | Outcome |
| --- | --- |
| 46133564425 | All GNU/Linux targets evaluate, in 4 minutes, except `packages.x86_64-linux.openwrt`, which stops at a hash mismatch in the package index of the OpenWrt image builder; on macOS, in 3 minutes, `darwinConfigurations.lexi` evaluates and `darwinConfigurations.iris` fails.  nixfmt finds `flake.nix` unformatted; deadnix prints 14 lines and statix 36 |
| 46134021458 | Same, after the macOS job became optional |
| 46134384028 | `[pure]` check of the base itself |
| 46164547092 | Series mode on three commits pinning Emacs and emacs-overlay: every commit leaves every derivation the same on GNU/Linux and macOS |

## Squashed groups 4 to 6

The refactor squashed to 31 commits on 269a993: groups 4 to 6 in 17
commits, then the 14 commits of the graphic phase.  It differs from the
v7 tip 6d7baec in the quarantine step and the casks of
modules/darwin/homebrew.nix, and the comment of
modules/nixos/disko/image-builder.nix.

| Run | Outcome |
| --- | --- |
| 46318772019 | The squashed tip against the v7 tip: every NixOS target the same; iris and lexi change in their Brewfile and activation only; treefmt check passed |
| 46318784342 | Failed before evaluating: the base.patch of the tip comparison went into the series too |
| 46319585836 | Every commit evaluates, passes the treefmt check, and is left unchanged by `nix fmt`; `nix flake check` passed at commits 4, 12, 17, and 31.  Changes of galago that only `nixpkgs-patched` shows come from the abbreviated hashes of the pull request diffs that patched.nix fetches |

Commit 17, 3141a24, is the master of the flake.
