<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# darwin_setup.sh of the flake stops at its requirement checks before changing anything, and asks for the password once

`darwin-setup/darwin_setup.sh` is a snapshot of `scripts/darwin_setup.sh` of
the flake of yiyuz with uncommitted changes: the checks for Full Disk Access
and SIP come first, each shows an AppleScript dialog, and sudo asks for the
password once and keeps its cache alive in the background.

Runner: `macos-latest`, macOS 26.7.2, SIP disabled.

## requirements

`darwin-setup/requirements.sh` runs the setup as `runner`:

- Without a Full Disk Access row for `com.apple.Terminal` in the system TCC
  database, the setup showed its dialog, opened the Full Disk Access pane of
  System Settings, wrote `~/.zprofile` with the GitLab URL, and exited 1
  without running sudo.
- With the row and a stand-in `csrutil` that reports SIP enabled, it showed
  the SIP dialog with the `csrutil enable` command and exited 1 at the
  prompt to shut down (stdin was `/dev/null`), without running sudo or the
  shut down.  `osacompile` compiled the shut down AppleScript.

## password

A user `tester` in the admin group, with a password, a sudoers rule after
the runner's `%admin ... NOPASSWD` that requires the password, and
`timestamp_timeout=2`.  tester cannot read the system TCC database here, so
the test copy skips the Full Disk Access check.

- Control: after `sudo -v`, `sudo -n true` failed 150 s later, so the cache
  expires without a refresh.
- The setup asked once, then went through the Nix installer, which calls
  sudo itself, and `sudo nvram`, to the clone of the dotfiles 151 s in.

## Runs

- 48007408646: first try; the password job proved nothing, since the runner
  lets every admin run sudo without a password (0 prompts).
- 48008301621: both jobs passed with the results above.

## Notes

- `/etc/sudoers` of the runner has `%admin ALL = (ALL) NOPASSWD: ALL`; a
  rule in `/etc/sudoers.d/zz-<user>` with `PASSWD: ALL` overrides it, since
  sudo uses the last match.
- expect prints its `spawn` line with the whole command, so grep a log of
  expect for an anchored line, not a word the command contains.
