<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Darwin runners

## System

- System Integrity Protection is off, and the `runner` user has a logged-in
  GUI session, so launchd agents and event taps work.  Check SIP with
  `csrutil status`; load an agent with
  `launchctl bootstrap gui/$(id -u) <plist>`.
- The arm64 images (`macos-15`, `macos-26`, and `xcode-27`) boot without
  boot arguments (`sysctl -n kern.bootargs` prints nothing), and a job
  cannot reboot, so what needs `-arm64e_preview_abi`, such as the scripting
  addition of yabai, cannot load.
- Grant a privacy permission, here Accessibility, by writing the system TCC
  database:

  ```sh
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "
    INSERT OR REPLACE INTO access (service, client, client_type,
      auth_value, auth_reason, auth_version, flags)
    VALUES ('kTCCServiceAccessibility', '/usr/local/bin/program', 1,
      2, 4, 1, 0);"
  ```

  TCC checks the responsible process, which for anything started from the
  job's shell is the runner, so start the program as a launchd agent for TCC
  to check the program itself.  Restart it after the grant: a running process
  keeps its earlier answer.
- Permission to send Apple events to an app, such as System Events, lives in
  the user's TCC database instead, with the app's bundle identifier:

  ```sh
  sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "
    INSERT OR REPLACE INTO access (service, client, client_type,
      auth_value, auth_reason, auth_version,
      indirect_object_identifier_type, indirect_object_identifier, flags)
    VALUES ('kTCCServiceAppleEvents', '/usr/local/bin/program', 1,
      2, 3, 1, 0, 'com.apple.systemevents', 0);"
  ```

  On `xcode-27`, a beta of macOS 27, a job cannot open that database, not
  even with `sudo` ("unable to open database file"), so the program asks on
  first use instead (see [Prompts](#prompts)).
- Steps with `shell: bash` and scripts that start with `#!/usr/bin/env bash`
  run `/bin/bash`, which is Bash 3.2, so features of Bash 4 such as
  `mapfile` and `shopt -s autocd` fail.  macOS has no `timeout` either.
- `swiftc` is available for small helpers, such as posting or watching input
  events with CoreGraphics.
- Linkers sign aarch64 binaries ad hoc but not amd64 ones, for which
  `codesign -dv` fails.
- The `runner` user's password is unknown, and the LocalAuthentication dialog
  refused every scripted password.  To install a package through Installer's
  window, remove the quarantine with
  `xattr -d com.apple.quarantine <file>` and run
  `sudo security authorizationdb write system.install.software allow`.

## Prompts

The Local Network prompt ("Allow ... to find devices on local networks?")
appears the first time a program reaches the local network: a bundled app, a
program started from the job's shell (named after the runner's agent,
`hosted-compute-`), and Python alike; on aarch64 it appears again for the
runner's agent after the program.  Multicast waits for an answer, while
broadcast and loopback go out regardless; one unanswered listener stalled
17 minutes.  System Events sees no buttons on it, so click it by the text
that Vision reads from a screenshot, as `ui.swift` on branch
`cinq/2026-11-11-darwin-pkg` does.  Match the exact text `Allow`, since
`Don't Allow` contains it and comes first.  Vision also joins adjacent
buttons into one string, such as `CancelAllow`, and gives part of a string
the whole string's box, so place a click by the share of characters.

Programs that a job drives meet two more prompts:

- The Automation prompt ("... wants access to control System Events.app")
  appears the first time a program sends Apple events to System Events
  without a grant, as on `xcode-27`, where a job cannot write one.
- On macOS 15 and later, a launchd agent that captures the screen, such as
  skhd running `screencapture -i`, makes macOS ask whether it may "bypass
  the system private window picker", even with Screen Recording granted in
  the TCC database.

Such prompts are windows of `UserNotificationCenter`, which
`CGWindowListCopyWindowInfo` lists while one is up.  `desk allow` of
`probe/desk.swift` on branch `dotfiles/2026-12-03-skhd-kwm-bindings` clicks
Allow by its text as above, which worked on macOS 15 and 26.  On `xcode-27`,
Vision found no `Allow` although a screenshot taken just before shows the
prompt, so the prompts stayed up there.

## Driving the GUI

- System Events `keystroke` and `key code` type into the front window, and
  `set position` and `set size of window 1` of a process place its windows.
  The button with subrole `AXCloseButton` closes a window.
- Right after a window leaves fullscreen, System Events can briefly fail to
  find it (error -1728), so never let an `osascript` call end a step that
  runs `bash -e`; append `|| true`.
- F11 shows the desktop and never reaches the program; set the window's
  `AXFullScreen` attribute instead.
- `open -a Terminal` opens a Terminal window that System Events can type
  into without an Automation permission.
- To press keys as a keyboard does, for hotkey daemons such as skhd and for
  the shortcuts of macOS, post CGEvents from a `.hidSystemState` source to
  `.cghidEventTap`: each modifier first as a `flagsChanged` event with the
  flags held so far, then the key with those flags, plus `.maskSecondaryFn`
  on function and arrow keys, as a keyboard sets it and skhd expects.
  `desk press` of `probe/desk.swift` on branch
  `dotfiles/2026-12-03-skhd-kwm-bindings` does this, and `desk index` reads
  the desktops from SkyLight (`SLSCopyManagedDisplaySpaces`) without a
  window manager.
- The event tap of skhd sees keys before the shortcuts of macOS do, so a
  key that skhd binds never reaches them.  To show that a shortcut of macOS
  is still live, press it while skhd is stopped or in a mode without
  bindings.
- `CGWindowListCopyWindowInfo` always lists a window of Finder at layer
  -2147483603, the desktop, so count windows of layer 0 only.
- On macOS 26 and 27, `osascript -e 'clipboard info'` prints an
  `IOServiceMatching failed` line about `AppleM2ScalerParavirtDriver` before
  its answer, so match the class sought, such as `PNGf`, anywhere in the
  output.
- A fresh runner has one desktop.  To add more, open Mission Control with
  `open -a "Mission Control"` and click its add desktop button.  On macOS 15
  and 26, System Events clicks `button whose description is "add desktop"`
  of `group 2 of group 1 of group 1` of process "Dock".  On macOS 27 the
  Dock exposes no such button, and a click at the + adds one desktop, after
  which the Spaces bar collapses and later clicks miss.  The button sits at
  the end of the bar away from the Dock: 27 by 101 points from the top
  right with the Dock at the bottom, and 26 by 101 from the top left with
  the Dock on the right.
- Shortcuts of macOS live in `AppleSymbolicHotKeys` of
  `com.apple.symbolichotkeys`, such as 118 to 123 for switching to desktops
  1 to 6, 79 and 81 for the desktop on the left and right, and 30 and 31 for
  saving and copying a picture of a selected area.  Each value's
  `parameters` hold the character, the virtual key code, and the sum of the
  modifier masks (1048576 for cmd, 524288 for alt, 262144 for ctrl, and
  131072 for shift).  macOS reads them at login, so after writing them
  with `defaults`, apply them at once by running
  `/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u`
  as the `runner` user.
- jq prints a rounded -0.0 as `-0`, so round window frames with
  `map(round + 0)` before comparing them as text.
- On `macos-15` and `xcode-27`, a window that a program had just opened was
  once gone a moment later, which the job's rerun did not repeat.  On
  `macos-15`, an Alacritty window from `open -n` first came up as a process
  named `alacritty` that yabai left untiled.

## Screenshots and videos

`screencapture` records the GUI session without its own grant, since the
system TCC database grants Screen Recording to the runner:

```sh
screencapture -x screenshot.png
screencapture -x -V 5 video.mov
```

The region screenshot of macOS, by the shortcut of hot key 30 (or 31 for
the clipboard), takes a drag posted as CGEvents, such as `desk drag` of
`probe/desk.swift` on branch `dotfiles/2026-12-04-skhd-float-screenshot`,
but writes the file only once its floating thumbnail is gone, about five
seconds later, so wait up to 20 seconds.  It saves to `location` of
`com.apple.screencapture`, which may start with `~`; if that directory is
missing, it saves to the desktop instead of creating it.

`screencapture -V` writes frames only when the screen changes, with
timestamps out of order, so decode its video in order before picking a
moment.  It gave its last frame a length of about 15 minutes, so encode with
`-t`, and on a still screen it never ended, not even on SIGINT.  For long
recordings, use Homebrew's `ffmpeg`, stopped with SIGINT; its file stays
empty for about a minute:

```sh
command -v ffmpeg || HOMEBREW_NO_AUTO_UPDATE=1 brew install ffmpeg
ffmpeg -f avfoundation -i "Capture screen 0:none" video.mkv &
```
