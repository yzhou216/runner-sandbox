<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# skhd bindings that mirror kwm, checked with yabai on macOS 15, 26 and 27

The dotfiles lay out the skhd bindings of yabai like the kwm bindings of
their Linux desktop, with cmd for Super (`dotfiles/.config/skhd`), and the
user's nix-darwin flake binds the desktop shortcuts of macOS to cmd+1 to
cmd+6, cmd+semicolon and cmd+quote (`darwin/defaults.nix`, a copy of its
`modules/darwin/defaults.nix`).  This session switches a runner to that
configuration, with yabai 7.1.25, skhd 0.3.9, sketchybar and JankyBorders
from the Nixpkgs and nix-darwin revisions that the flake locks
(`darwin/flake.nix`), opens Alacritty windows, presses each binding as a
keyboard would (`probe/desk.swift`), and reads the windows and spaces from
yabai and the window server (`test.sh`).

## Runners

`macos-15`, `macos-26` and `xcode-27` (macOS 27.0.1 beta), all arm64.  SIP
is off but the boot argument `-arm64e_preview_abi` is missing, so yabai runs
without its scripting addition.

## Outcome

Run 47141348041: 52 checks pass on macOS 15 and 26, among them focus, swap
and zoom with the largest window, fullscreen and maximize, the stack and
float layouts, rotation, gaps, the bar, the floating mode with move, resize
and snap, the passthrough mode, sending windows to spaces, the desktop
shortcuts, clicks on the space items of sketchybar, the region screenshot,
Spotlight, reload, the log out dialog and the lock.  Sticky windows need the
scripting addition, and sending to another display a second display, so
those are recorded only.

On macOS 27, 50 checks pass in the same run (its second attempt; the first
lost a window that cmd - return opened), all but Spotlight and the lock,
which a consent dialog of macOS held up: there `desk allow` read no text
from its screenshot, likely for want of a screen recording grant of its
own.  macOS 27 shows that
`yabai -m window --space N` still works on macOS 27 without the scripting
addition, while `space --focus` does not (session
dotfiles/2026-12-03-yabai-space-focus).

## Notes for later sessions

- The user's Dock sits on the right, which puts the + of Mission Control at
  the left end of the Spaces bar, at 26 by 101 points on macOS 27
  (run 47088160375).
- The job's bash is `/bin/bash` 3.2, without `mapfile`.
- On macOS 27, only root can open the user's TCC database, so an Apple
  events grant takes `sudo sqlite3`.
- skhd running `screencapture -i` makes macOS 15 and later ask whether
  skhd may bypass the private window picker.  `desk allow` clicks Allow by
  its text, which Vision reads from a screenshot.
- `window --toggle windowed-fullscreen` leaves the room of the menu bar,
  31 points, even with the menu bar hidden by `_HIHideMenuBar`, which takes
  a new login.
- jq rounds -0.0 to `-0`; add 0 to compare frames as text.

Earlier runs: 47087200197 and 47088160375 (cancelled and no desktops),
47091241941 (`mapfile`), 47093514636 (macOS 26 and 27, two test
expectations wrong), 47097503203 (macOS 15 added).
