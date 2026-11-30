<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake refactor2/plumbing: ten commits on the inputs, lock, workflows, and scripts, on e2503c4

This session checks the branch refactor2/plumbing of
[yzhou216/flake](https://github.com/yzhou216/flake), ten commits on master
e2503c4, one patch each in `flake-check/series`:

1. `1d0e44e flake: take the facter module from nixpkgs`
2. `a0d5205 flake: give the patched systems the version of their nixpkgs`
3. `bd6eb28 flake: stop passing the inputs to the NixOS modules`
4. `378baca treefmt: drop the exclude of the old report directory`
5. `aa38932 treewide: name the package overrides among the reasons for --impure`
6. `7fd814a flake: let openwrt-imagebuilder follow nixpkgs`
7. `c5d7a7a flake: drop mac-app-util`
8. `3a7d202 flake: stop setting up the Intel prefix of Homebrew`
9. `d37b9d3 workflows: build galago at minute 17 of every hour`
10. `c2be1d8 scripts: stop darwin_setup.sh on unset variables and failed pipelines`

The series run tested these commits with earlier messages; only the
messages were reworded afterwards, to state what the run showed, and each
commit keeps the tree that the run tested (`git log --format=%T` gives
a80aed9, 5970d07, 39abc72, aa2ed94, 2f7f386, 019e852, 68a4076, 07aafef,
230db88, and 6023104).

The harness is that of `flake/2026-11-30-group8-disko` (`flake-check/`,
`.github/workflows/flake-check.yml` and `flake-series.yml`), with these
changes:

- `flake-check/base` is e2503c4, `flake-check/flake-check-at` runs
  `nix flake check` at commit 10, there is no `base.patch`, and
  `galago-disko/` is gone.
- `flake-check/values` lists attributes that `run.sh` evaluates with
  `nix eval --json` in both trees, in one evaluation per tree, and
  reports in a table of values that the series summary picks up: the
  version, revision, and toplevel name of each NixOS system, the settings
  of the facter module, and the Homebrew prefixes and the mac-app-util
  line of the Macs.  The series run also had a value for the
  `setup-homebrew` text, which named no prefix in either tree and was
  dropped.
- `run.sh` says when `nix flake lock` leaves flake.lock unchanged, and
  runs shellcheck on the `*.sh` of both trees among the lints.
- `flake-check.yml` has a job `build-darwin` on `macos-latest` for a
  commit message with `[build-darwin]`, which builds what
  `flake-check/build-darwin` lists through `build.sh`, now given the list
  in `BUILD_LIST`.
- `darwin-setup/probe.sh`, run by `.github/workflows/flake-darwin-setup.yml`,
  checks on macOS the commands that the pipelines of
  `scripts/darwin_setup.sh` test, and the `nix-daemon.sh` of Nix, under
  `set -euo pipefail`, without running the setup script.

All runs used `ubuntu-latest`, and `macos-latest` for Darwin.

## Results

| Run | Outcome |
| --- | --- |
| 46512292517 | Series of the ten commits, every job green.  `nix flake lock` left flake.lock unchanged at every commit, the treefmt check passed, `nix fmt` changed nothing twice, nixfmt, deadnix, and shellcheck reported nothing, statix gave the same 7 lines as the base, and `nix flake check --impure --all-systems --keep-going` passed at commit 10.  Commit 1 changes no derivation, toplevels included; only `hardware.facter.enable` turns true on galago and router, and every facter setting listed in `values` stays the same.  Commit 2 changes the toplevel and vmWithDisko of galago and router, and the version from 27.05pre-git to 27.05.20261127.7387b85, with the revision 7387b85bd88e; nix-diff shows nixos-version, os-release, issue, and boot.json changing, and the rest through them.  Commits 3, 5, 6, 9, and 10 change only the treefmt check; openwrt stays the same at commit 6.  Commit 4 changes the two formatters.  Commit 7 changes iris and lexi, whose activation script loses the sync-trampolines line.  Commit 8 changes iris and lexi, with the /usr/local prefix of nix-homebrew turned off.  Darwin jobs ran for commits 1, 2, 3, 5, 6, 7, and 8 |
| 46512420578 | Probe of darwin_setup.sh on macOS 26.7.2 with Bash 3.2.57: `csrutil status` (SIP disabled on the runner) and the TCC query of sqlite3 exit 0, both tests of the script answer as before under pipefail, an empty `"$@"` passes under `set -u`, and the nix-daemon.sh of Nix 2.36.0 puts nix on PATH under `set -euo pipefail` in an empty environment, also sourced twice |
| 46519959483 | The ten commits as one `flake.patch`: the evaluation on GNU/Linux matches the series combined, and `[build-darwin]` built `darwinConfigurations.iris.system` on macos-latest in 14 minutes, as `/nix/store/21sld5an3wqvcv012501a8i44ryvrlhj-darwin-system-26.11.594c680`, with 1951 paths in its closure |
