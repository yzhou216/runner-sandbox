<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: darwin_setup.sh end to end on macOS

This branch tested `scripts/darwin_setup.sh` of
[gitlab.com/yiyuz/flake](https://gitlab.com/yiyuz/flake), the script that sets
up the Macs iris and lexi, as a series of commits rewrites it.  The candidate
flake is e018cd6 with [darwin-setup/flake.patch](darwin-setup/flake.patch)
applied, which lists the commits that it holds: four reviewed commits on the
flake, then the script as it set up the Macs, verbatim, and one commit per
cleanup.

## How

[.github/workflows/darwin-setup.yml](.github/workflows/darwin-setup.yml) runs
on `macos-latest`, which was macOS 26.7.2 on arm64 (image `macos-26-arm64`
20261123), as a matrix with `fail-fast: false`:

- `lexi`;
- `iris`, with the test-only override `ids.gids.nixbld = 350`;
- `iris` as is, which is expected to stop at the GID of the nixbld group.

Each job creates the primary user, which is named after the system, places
the candidate flake in `~/.config/flake` of that user, so that the clone of
the flake is skipped, and runs the script of the candidate as that user, in an
environment as bare as that of a new login.  First, it checks the usage
errors: without an argument, with two, and with a single argument of `''`,
`iris lexi`, `lexi$(touch ...)`, or `lexi;id`, the script must print its
usage and stop with status 2, before it writes `~/.zprofile` or runs anything
in the argument.  Then it runs the script four times:

- run 1, as typed in Terminal,
  `bash <(curl -fL file://.../darwin_setup.sh) <system>` from a login zsh,
  before Full Disk Access is granted: it writes the relaunch line to
  `~/.zprofile`, installs Nix with the official installer (Nix 2.36.0), and
  stops at the check for Full Disk Access;
- run 2a, after Full Disk Access is granted to `com.apple.Terminal` in the
  system TCC database, as the relaunch line runs it, from a login zsh that
  reads `~/.zprofile`, with the URL of the line pointed at the script under
  test, and with a stand-in for csrutil that reports SIP enabled, as on a
  fresh Mac: it stops at the check for SIP, asks for return to power off, and
  must leave the relaunch line in place for the login after recovery;
- run 2, as the relaunch line runs it again, with a stand-in for csrutil that
  reports the custom configuration that the script asks for, which also lists
  lines such as `Kext Signing: enabled`: it clones the dotfiles from GitLab,
  runs make and stow, switches with nix-darwin, changes the login shell,
  removes `~/.zprofile`, and asks for return to reboot;
- run 3, once more from the new login shell, after the setup.

A login zsh runs `/bin/bash` of macOS, 3.2.57, for runs 1, 2a, and 2, which
the job prints, and the new login shell runs the bash of the configuration,
5.3p20, for run 3.

The password goes to standard input, and the prompts get empty lines.  The
password is a test-only one with blanks, a backslash, and a `*`, and is
public.

Test stand-ins, in `darwin-setup/`:

- `sudo`, installed as `/usr/local/bin/sudo`, which comes before
  `/usr/bin/sudo` in every PATH that path_helper or nix-darwin builds: it logs
  each call, checks the password that the script passes with `-S` against the
  test password, logs the bash that passed it, refuses to shut down, halt, or
  reboot, and runs the rest with the real sudo, which needs no password on the
  runner;
- `refuse`, installed as `shutdown`, `halt`, and `reboot` in `/usr/local/bin`,
  in case anything reaches them without sudo;
- `csrutil-enabled` and `csrutil-custom`, installed in turn as
  `/usr/local/bin/csrutil` for runs 2a and 2, since the runner's SIP is
  disabled altogether: the first reports `System Integrity Protection status:
  enabled.`, the second the custom configuration that
  `csrutil enable --without fs --without debug --without nvram` leaves, in
  the form that csrutil prints on Apple Silicon;
- `as-user`, which runs a command as the primary user with a bare
  environment.

After run 2a, the job checks that the run stopped at the check for SIP before
it set the boot argument, that the shutdown was refused, and that
`~/.zprofile` holds the relaunch line again, with the URL of
www.iloveiris.com.  After run 2, it checks that every password went from
`/bin/bash`, that `/run/current-system` and the system profile are the
`darwinConfigurations.<system>.system` of the flake, that nix-darwin is the
revision that `flake.lock` pins and that the `darwin-rebuild` that switched is
the one of the configuration, the host name, Lix as `nix`, the links in
`/etc`, the login shell in `dscl`, that `~/.zprofile` is gone, the dotfiles
and the links that stow made, the boot argument in NVRAM, Homebrew in
`/opt/homebrew`, and the casks in `/Applications`.  After run 3, it checks that
the run succeeded, cloned nothing, switched to the same system, and left no
`~/.zprofile`.  In the job for iris as is, run 2 must stop at the GID of the
nixbld group and leave the relaunch line in place.

## Workarounds for the runner

Each one is a step marked "runner only" in the workflow:

- The runner's Homebrew in `/opt/homebrew` moves away, since nix-homebrew
  refuses to take over an installation it did not make, and a fresh Mac has
  none.
- `/etc/shells` gets back the content that macOS ships, since the runner's
  image adds `/usr/local/bin/pwsh` and nix-darwin refuses to replace an
  `/etc/shells` whose content it does not know (run 46202876541).
- Full Disk Access of Terminal is revoked before run 1, since the runner's
  image grants it and a fresh Mac does not; run 2 grants it again.
- The launch agents of the primary user go into `~/Library/LaunchAgents`
  before run 2, built from the configuration with its own Lix.  nix-darwin
  loads them with `launchctl asuser`, and launchctl aborts with status 134
  for a user who has no GUI session, which stopped the activation (run
  46204610420).  The probe workflow shows that an SSH session does not help
  (runs 46206007241 and 46206751481).  On a Mac, the user runs the script in a
  GUI session of their own; here, nix-darwin finds the agents up to date and
  goes on.  The agents are thus not loaded in the test.
- The user gets sudo without a password, as the runner has.

## Test-only overrides

These change the candidate flake in the workflow, after the patch, and the
job log shows them.  They stand for findings about the flake, not the script:

- iris: `ids.gids.nixbld = 350`, as lexi sets it.
- both: `homebrew.caskArgs.no_quarantine` and the casks `discretescroll` and
  `libreoffice` are dropped, so that `brew bundle` passes.

## Runs

| Run | What | Outcome |
| --- | --- | --- |
| 46202876541 | A first draft of the script, with Terminal granted Full Disk Access by the runner's image | Nix installed, the dotfiles set up, and the system built in one run, but the activation stopped at `/etc/shells`, which the runner's image changed; iris as is stopped at the nixbld GID |
| 46204610420 | `/etc/shells` restored, Full Disk Access revoked before run 1 | Run 1 stopped at the check for Full Disk Access as it should; in run 2 the activation stopped at the first launch agent of the user, as launchctl aborted |
| 46206007241, 46206547595, 46206751481 | The probe workflow (`[probe]`); the first stopped at the first failing command, the other two ran without errexit | `launchctl asuser <uid> ... launchctl load` aborts with status 134 for a user without a GUI session, with or without an SSH session open, and `launchctl bootstrap user/<uid>` fails with status 5 |
| 46207652945 | | Cancelled before it started, for a reworded commit |
| 46208308076 | The user sharing the UID of runner, to get its GUI session | `dscl` refuses a second user with that UID |
| 46208728129 | The launch agents put in place first | That step picked the man output of Lix; iris as is passed |
| 46211513137 | | Run 2 reached Homebrew, where every cask failed on `--no_quarantine`; iris as is passed |
| 46212940063 | `caskArgs.no_quarantine` dropped | `brew bundle` failed on the disabled cask discretescroll, and on iris also on the checksum of libreoffice; iris as is passed |
| 46214431246 | discretescroll dropped | lexi passed run 2 and its checks, then run 3 stopped at the check for Full Disk Access: the sqlite3 that the configuration installs rejects the double-quoted service; iris failed on the checksum of libreoffice again; iris as is passed |
| 46216232732 | The series with the TCC query quoted, libreoffice dropped | All three jobs passed: lexi and iris (with its override) through all three runs and the checks, iris as is stopped at the nixbld GID |
| 46224212648 | The series after review: the relaunch line written on every run, the name of the system checked for its characters, a failing open ignored, and a corrected commit message; the usage check, run 2a with SIP enabled, and the csrutil stand-in for run 2 added | All three jobs passed: lexi and iris (with its override) through the usage check, all four runs, and the checks, iris as is stopped at the nixbld GID with the relaunch line in place |

Each push also started the workflow that its commit message did not select,
which skipped its job; those runs are left out of the table.  Run 46224212648
tested the final `darwin-setup/flake.patch`, which has not changed since.

## Results

- Without exactly one name of letters, digits, underscores, and hyphens, the
  script prints its usage and stops with status 2, and writes nothing.
- Run 1 installs Nix 2.36.0, writes
  `bash <(curl -fL https://www.iloveiris.com/darwin_setup) <system>` to
  `~/.zprofile`, and stops with status 1 and "Grant Full Disk Access for
  Terminal in System Settings before continuing! Aborting...".
- Run 2a, the relaunch after the grant with SIP enabled, stops with "Disable
  SIP before executing! Aborting...", asks for return, passes the shutdown to
  sudo, which the stand-in refuses, and leaves the relaunch line in
  `~/.zprofile`, written again by that run, so that the login after recovery
  runs the setup again.
- A login zsh has no nix on PATH when it reads `~/.zprofile`, which the step
  before run 2 shows; run 2 sources the profile of the Nix daemon instead of
  installing Nix again.
- Run 2, with SIP in the custom configuration, passes the check for SIP and
  sets up the system: `/run/current-system` and the system profile are
  the configuration of the flake, nix-darwin is 594c680, as `flake.lock` pins,
  the `darwin-rebuild` that switched is the one in the system, `nix` is Lix
  2.95.4, the host name is `air` for lexi and `m1` for iris, the login shell is
  `/run/current-system/sw/bin/bash`, `~/.zprofile` is gone, the dotfiles are
  on their darwin branch with the links that stow made, and NVRAM holds
  `boot-args -arm64e_preview_abi`.  nix-darwin itself moved the
  `/etc/bashrc`, `/etc/zshrc`, `/etc/zprofile`, and `/etc/nix/nix.conf` that
  macOS and the Nix installer left to `.before-nix-darwin`, since it knows
  their content.
- Run 3 succeeds without cloning anything and switches to the same system.
- Every password that the script passed to sudo arrived unchanged, from
  `/bin/bash` 3.2.57 in runs 2a and 2, and from the bash 5.3p20 of the
  configuration in run 3.

## Findings about the flake

- iris does not activate on a fresh install of Nix: the installer creates the
  nixbld group with GID 350, while nix-darwin expects 30000 at state version
  4, and stops with "error: Build user group has mismatching GID, aborting
  activation".  lexi sets `ids.gids.nixbld = 350`.
- `homebrew.caskArgs.no_quarantine = true` makes every cask fail with
  "Error: invalid option: --no_quarantine" under the Homebrew that
  nix-homebrew pins, so `brew bundle` and with it every activation fails.
- The cask discretescroll is disabled since 2026-09-01, as it fails the
  Gatekeeper check, which also makes `brew bundle` fail.
- Some mirrors served the disk image of LibreOffice 26.8.3 with a checksum
  other than the one of the cask, which documentfoundation.org also gives, so
  this may pass elsewhere or later.

## Finding about the hosted script

https://www.iloveiris.com/darwin_setup still serves the script as it set up
the Macs, byte for byte (Last-Modified 2024-10-02).  Until the new script is
published there, the relaunch line and the one-liner run the old script, which
ignores the argument and switches to the removed `.#m1`.
