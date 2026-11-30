<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: group 7 v2 of yzhou216/flake, three commits on 3141a24

This session checks a smaller rebuild of group 7 of the flake's refactor
on its master, 3141a24.  The first commit moves sound, printing, the
touchpad, Bluetooth, the backlight, and the video group from tty into
graphic and enables polkit next to automatic-timezoned; the second keeps
the graphics stack of nixos-facter-modules off on tty machines; the
third leaves a TODO above keyd.  The harness is that of
`flake/2026-11-29-squash-groups-4-6`, with no `base.patch`, and with
`flake-check/build.nix` rewritten for this series:

- `@evalCompare` evaluates settings and derivations of galago and router
  in both trees in one evaluation, so that the impure fetches of the
  flake resolve alike for both.
- `@themesRouter` builds the t3code-modus-themes of router in both
  trees, with the Emacs of its daemon, and compares the files.
- `@routerClosure` builds router in both trees and lists its closure.
  The out-of-tree bcachefs module fails to build against Linux 7.4-rc4
  on the base as well, so both systems leave it out through
  `boot.bcachefs.modulePackage` and `boot.initrd.allowMissingModules`.
- `@routerWhy` runs `flake-check/closure-why.py` on those closures: the
  size of each, and what refers to the packages that the series moves.

All runs used `ubuntu-latest` and, for the Darwin configurations,
`macos-latest`.

| Run | Outcome |
| --- | --- |
| 46339216377 | Series with the first messages, same trees: every commit evaluates, passes the treefmt check, and is left unchanged by `nix fmt`; `nix flake check --impure --all-systems --keep-going` passed at commit 3.  galago and every other target stay the same at every commit; router changes at commits 1 and 2 only |
| 46339216335 | Tip against master: iris and lexi the same on macOS, galago the same; router's themes build with emacs-31.1 and match master; `@routerClosure` failed on the bcachefs module of Linux 7.4-rc4, in both trees |
| 46341358702 | Series with the second messages: same as 46339216377 |
| 46341358688 | Tip against master again: router's closure goes from 2474 paths and 28366567208 bytes to 2404 paths and 27830225784 bytes, without the bcachefs module |
| 46342301920 | `@routerWhy`: rtkit, colord, libinput, acpilight, and mesa leave the closure; cups and cups-lib stay through ghostscript, GTK, Electron, Racket, and the JDKs, bluez through PipeWire of SDL 3 of ffmpeg, and mesa-libgbm through SDL 3 and Electron; polkit, automatic-timezoned, and keyd stay |
| 46343119717 | Series at the final hashes 5a67515, 6af249c, and e867846: same as 46339216377, with the same router derivations at each commit |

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
