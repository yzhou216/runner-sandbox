<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: nix-darwin step that removes the quarantine of the Homebrew casks

This branch tested a commit of [gitlab.com/yiyuz/flake](https://gitlab.com/yiyuz/flake)
on top of its unpushed branch refactor/integration (5dfd131, the tree in
[flake/](flake)), given as [cask-quarantine/step.patch](cask-quarantine/step.patch):
`darwin: remove the quarantine of the casks after activation`.  Homebrew
removed `--no-quarantine`, so every cask that `brew bundle` installs keeps
the `com.apple.quarantine` attribute.  The commit adds to
`system.activationScripts.postActivation`, which nix-darwin runs right after
its homebrew activation, a step that asks `brew info --cask --json=v2`, as
the Homebrew user, for the apps of the casks in `homebrew.casks` and runs
`xattr -drs com.apple.quarantine` on each app whose bundle has the attribute.

## How

[.github/workflows/flake-cask-quarantine.yml](.github/workflows/flake-cask-quarantine.yml)
runs on `macos-latest`, which was macOS 26.7.2 (25G332) on arm64.  It sets
the flake up with its own `scripts/darwin_setup.sh`, as the branch
`flake/2026-11-28-darwin-setup` does, whose helpers are in
[darwin-setup/](darwin-setup) and whose workarounds for the runner it keeps.
The user's flake is a Git repository with two branches: `control`, which is
5dfd131, and `candidate`, which adds the commit.  Both drop the casks
`discretescroll` and `libreoffice`, which cannot install on the runner
(test-only), and keep `scroll-reverser`, `signal`, and `steam`.

- lexi (upgrade): the setup activates `control`, whose apps must have the
  attribute; then a dangling symbolic link goes into `Steam.app`
  (test-only), the flake switches to `candidate`, and the setup runs again
  (run 3), after which no file of a managed app may have the attribute; and
  once more, which must change nothing.
- iris (fresh): the setup activates `candidate`, after which no file of a
  managed app may have the attribute; then once more, which must change
  nothing.

Both install the cask `rectangle`, outside `homebrew.casks`, before their
last runs, and its app must keep the attribute.  The runner's image sets
`HOMEBREW_CASK_OPTS=--no-quarantine`; the setup and every brew command of
the test run with a bare environment without it.  "Changes nothing" means
that the setup succeeds, `/run/current-system` stays the same, and no file
of a managed app has a change time after a marker made before the run.

[cask-quarantine/check](cask-quarantine/check) prints `xattr -p` of each
bundle and the number of its files that have the attribute;
[cask-quarantine/setup-again](cask-quarantine/setup-again) runs the setup
again from the user's login shell and checks the line of the step and the
absence of its warnings.

## Runs

| Run | What | Outcome |
| --- | --- | --- |
| 46312676157 | | Cancelled while queued, for a reworded comment |
| 46312925734 | The commit with `xattr -dr` | Both jobs passed; the probe showed that `xattr -dr` fails on a dangling symbolic link |
| 46315140500 | The final commit, with `xattr -drs`, and a dangling link in `Steam.app` | Both jobs passed |

## Results

- Control, without the step (lexi): every managed app has the attribute
  that Homebrew writes, although the flake sets
  `LaunchServices.LSQuarantine = false`:

  ```
  $ xattr -p com.apple.quarantine "/Applications/Scroll Reverser.app"
  0181;6b0ca4f0;Homebrew\x20Cask;B2985339-3191-4A3C-8F80-24F3C905D01D
  (exit status 0; 147 files of the bundle have the attribute)
  $ xattr -p com.apple.quarantine "/Applications/Signal.app"
  0181;6b0ca4f1;Homebrew\x20Cask;0EFDC615-3E6F-4557-A4F1-48041CCDBB3C
  (exit status 0; 572 files of the bundle have the attribute)
  $ xattr -p com.apple.quarantine "/Applications/Steam.app"
  0181;6b0ca4f0;Homebrew\x20Cask;722F5BDC-8DBA-455E-85D5-F6F85987D3EF
  (exit status 0; 113 files of the bundle have the attribute)
  ```

- With the step, after the first activation (lexi run 3 and iris run 2):
  the activation succeeds and prints only
  `removing the quarantine of the Homebrew casks...`, and no file of a
  managed app has the attribute, `Steam.app` with its dangling link
  included:

  ```
  $ xattr -p com.apple.quarantine "/Applications/Signal.app"
  xattr: /Applications/Signal.app: No such xattr: com.apple.quarantine
  (exit status 1; 0 files of the bundle have the attribute)
  ```

- The second activation with the step succeeds, prints the same line,
  switches to the same system, and changes no file of the managed apps.
- `Rectangle.app`, outside `homebrew.casks`, keeps its attribute through
  every activation (276 files).
- `brew info --cask --json=v2` gives each app artifact with its `target`,
  such as `{'app': ['Signal.app'], 'target': '/Applications/Signal.app'}`.
- Probe of `xattr` on macOS 26.7.2: `xattr -d` of an absent attribute fails,
  `xattr -dr` on a directory without it succeeds, `xattr -p` of a missing
  path fails, `xattr -dr` on a bundle with a dangling symbolic link removes
  the attribute from every file but exits with status 1, and `xattr -drs`
  on that bundle exits with status 0.
