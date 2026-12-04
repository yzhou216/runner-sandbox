<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# skhd master ratio and float keys and the region screenshots of macOS, checked with yabai on macOS 15, 26 and 27

The dotfiles lay out the skhd bindings of yabai like the kwm bindings of
their Linux desktop (`dotfiles/.config/skhd`).  This session checks four
changes to them and to the user's nix-darwin flake (`darwin/defaults.nix`,
a copy of its `modules/darwin/defaults.nix`):

- cmd - h and cmd - l move the split beside the largest window, which
  stands in for the master of kwm, by 0.05
  (`yabai -m window largest --ratio rel:-0.05` and `rel:0.05`).
- cmd + alt - space toggles floating on the focused window.
- cmd + ctrl - l, a duplicate of cmd + ctrl - h, is gone.
- Region screenshots are the shortcuts of macOS instead of skhd running
  `screencapture -i`: symbolic hot key 30 (save a picture of a selected area
  as a file) on cmd+alt+s, 31 (copy one to the clipboard) on
  cmd+ctrl+alt+s, `screencapture.location` set to `~/Pictures/Screenshots`,
  and the activation makes that directory.

It reuses the runner setup, `probe/desk.swift` and `test.sh` of session
`dotfiles/2026-12-03-skhd-kwm-bindings`, whose checks all run again.

## Runners

`macos-15`, `macos-26` and `xcode-27` (macOS 27 beta), all arm64, with
yabai 7.1.25 and skhd 0.3.9 from the Nixpkgs that the flake locks.

## Outcome

Run 47247662269 (commit ce4e13e): all 67 checks pass on macOS 15 and 26.
On macOS 27, 65 pass, all but Spotlight and the lock, which wait on the
dialog "skhd wants access to control System Events.app", as in the earlier
session, since `desk allow` reads no text there.  Among the checks:

- cmd - l and cmd - h change the width of the largest window, the first
  child on the left, by 51 points, 0.05 of the 1018 points inside the
  padding (506, 557, 506, 455, 405 and back to 506), and with the tree
  mirrored, the largest window on the right shrinks on cmd - l and grows
  on cmd - h.
- cmd + alt - space floats the focused window and tiles it again, and no
  Finder search window opens, though the same keys in the passthrough mode
  open one.
- cmd + ctrl - l leaves the focus and every frame alone, and cmd + ctrl - h
  still goes to the largest window and back.
- The activation makes `~/Pictures/Screenshots`, owned by the user;
  cmd+alt+s and a drag save a 301 by 201 PNG there and leave the clipboard
  alone; cmd+ctrl+alt+s and a drag put a PNG on the clipboard and save no
  file; and no consent prompt appears.
- The checks of the earlier session give the results they gave there.

Run 47244711690 (commit 98775ff), before the activation made the
directory: macOS 26 passed all 65 checks and macOS 27 all but Spotlight
and the lock, and the screenshot without the directory went to the
desktop.  On macOS 15 a window that yabai never tiled vanished, which
failed 18 checks that act on it.

## Notes for later sessions

- `yabai -m window SEL --ratio rel:D` adds D to the ratio of the parent of
  the window, which is the share of its first child, the window on the left
  or top.  `split-child` in `yabai -m query --windows` says which child a
  window is, and `space --mirror y-axis` swaps them.
- `largest` is the first leaf with the greatest area, so of two equal
  halves the first child.  Growing "the largest" in place of moving the
  split would swing back and forth there: the window that shrank past its
  neighbor is no longer the largest (macOS 15 in run 47244711690, with two
  windows, shows the selector switching).
- Symbolic hot key 65 (Finder search window, cmd+alt+space) is on by
  default on all three, yet skhd's event tap gets the keys first; in the
  passthrough mode of skhd they reach macOS, which opens
  `Searching "This Mac"`.
- `screencapture.location` may start with `~`, which macOS expands, but
  while the directory is missing macOS saves to `~/Desktop` and does not
  make it.
- The region screenshot of macOS takes the drag that `desk drag` posts, as
  `screencapture -i` does, and asks for no consent.  It saves the file only
  once its thumbnail goes, after about 5 seconds.
- `desk windows Finder` always lists the desktop window of Finder, at layer
  -2147483603; keep layer 0.
- On macOS 26 and 27, `osascript -e 'clipboard info'` prints
  `IOServiceMatchingfailed for: AppleM2ScalerParavirtDriver` first.
- On macOS 15, the second Alacritty window of `test.sh windows` once came
  up as app `alacritty` that yabai did not tile and later lost (run
  47244711690); the next run passed.
