<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# yabai cannot focus desktops on macOS 27; macOS's own cmd+N shortcuts can

The dotfiles bind `cmd - 1` to `cmd - 6` in skhd to
`yabai -m space --focus N || yabai -m space --focus recent`.  On a Mac that
was set up fresh on macOS 27, those keys stopped switching desktops while the
other skhd hotkeys kept working.  This session runs the user's skhdrc and
yabairc with yabai 7.1.25 and skhd 0.3.9 from the same Nixpkgs and nix-darwin
revisions that the user's flake locks (`darwin/flake.nix`), presses the keys
as a keyboard would (`probe/space.swift`), and reads the active desktop from
the window server.

## Runners

`macos-26` (macOS 26.7.2, arm64) and `xcode-27` (macOS 27.0.1, arm64, a beta
image).  SIP is disabled on both, but the boot argument `-arm64e_preview_abi`
is missing and a runner cannot reboot, so yabai runs without its scripting
addition.

## Outcome

Run [47012418711](https://github.com/yzhou216/runner-sandbox/actions/runs/47012418711),
both jobs green:

| Stage | macOS 26.7.2 | macOS 27.0.1 |
|---|---|---|
| skhd and yabai as configured | cmd+2, cmd+3, cmd+1 switch | cmd+2 stays; `yabai -m space --focus 2` exits 0 and stays |
| Switch to Desktop 1-6 bound to cmd+1-6 by nix-darwin's `CustomUserPreferences`, skhd binds removed | stays | stays |
| The same, with `activateSettings -u` in the activation | switch | switch |
| `activateSettings -u` by hand | switch | switch |

So the symptom reproduces on macOS 27 only, and the fix is the symbolic hot
keys 118 to 123 of `com.apple.symbolichotkeys`, applied with `activateSettings
-u` during activation, since macOS otherwise reads them at the next login.

## Notes for later sessions

- A fresh runner has one desktop.  Mission Control adds more: on macOS 26,
  System Events clicks `button whose description is "add desktop"` of
  `group 2 of group 1 of group 1` of process "Dock"; on macOS 27 the Dock
  exposes no such button, and a click on the + at 27 by 101 points from the
  top right adds one desktop, after which the bar collapses (`test.sh
  desktops`).
- The job's PATH lacks `/run/current-system/sw/bin` after a nix-darwin switch
  with `programs.bash.enable = false` (run 47004088034).
- `SLSGetActiveSpace` and `SLSCopyManagedDisplaySpaces`, loaded with `dlsym`
  from SkyLight, read the active desktop without yabai.
- Moving windows with `cmd + alt - N` (`yabai -m window --space N`) was not
  measured: the `window` step recorded nothing.

Earlier runs: 47004088034 (yabai not on PATH), 47007958866 (no desktops
added), 47009944703 (one desktop added on macOS 27).
