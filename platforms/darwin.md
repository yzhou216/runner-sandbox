<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Darwin runners

## System

- System Integrity Protection is off, and the `runner` user has a logged-in
  GUI session, so launchd agents and event taps work.  Check SIP with
  `csrutil status`, and load an agent with
  `launchctl bootstrap gui/$(id -u) <plist>`.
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
- `swiftc` is available for small helpers, such as posting or watching input
  events with CoreGraphics.
- Linkers sign aarch64 binaries ad hoc, but not amd64 ones, for which
  `codesign -dv` fails.
- The password of the `runner` user is unknown, and the LocalAuthentication
  dialog refused every scripted password.  To install a package with
  Installer's window, remove the quarantine with
  `xattr -d com.apple.quarantine <file>` and run
  `sudo security authorizationdb write system.install.software allow`.

## Prompts

The Local Network prompt ("Allow ... to find devices on local networks?")
comes up the first time a program reaches the local network: a bundled app, a
program started from the job's shell (named after the runner's agent,
`hosted-compute-`), and Python alike, and on aarch64 a second time for the
runner's agent after the program.  Multicast waits until someone answers,
while broadcast and loopback go out regardless; one unanswered listener
stalled 17 minutes.  System Events sees no buttons on it, so click it by
the text that Vision reads from a screenshot: `ui.swift` on branch
`cinq/2026-11-11-darwin-pkg` does that.  Match the exact text `Allow`, since
`Don't Allow` holds it too and comes first.  Vision also joins buttons that
sit side by side into one string, such as `CancelAllow`, and gives part of a
string the whole string's box, so place a click by the share of characters.

## Driving the GUI

- System Events `keystroke` and `key code` type into the front window, and
  `set position` and `set size of window 1` of a process place its windows.
  The button whose subrole is `AXCloseButton` closes a window.
- Right after a window leaves fullscreen, System Events can fail to find it
  for a moment (error -1728), so never let an `osascript` call end a step
  that runs `bash -e`; append `|| true`.
- F11 shows the desktop and never reaches the program; set the attribute
  `AXFullScreen` of the window instead.
- `open -a Terminal` opens a Terminal window that System Events can type
  into, with no Automation permission.

## Screenshots and videos

`screencapture` records the GUI session without a grant of its own, since the
system TCC database grants Screen Recording to the runner:

```sh
screencapture -x screenshot.png
screencapture -x -V 5 video.mov
```

`screencapture -V` writes a frame only when the screen changes, with
timestamps out of order, so decode its video in order before picking a
moment; it gave its last frame a length of about 15 minutes, so encode with
`-t`; and on a still screen it never ended, not even on SIGINT.  For long
recordings, use `ffmpeg` from Homebrew, stopped with SIGINT, whose file stays
empty for about a minute:

```sh
command -v ffmpeg || HOMEBREW_NO_AUTO_UPDATE=1 brew install ffmpeg
ffmpeg -f avfoundation -i "Capture screen 0:none" video.mkv &
```
