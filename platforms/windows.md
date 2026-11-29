<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Windows runners

## System

- Jobs run as `runneradmin`, elevated, in the console session, so windows
  that a step opens show on the desktop.
- Git's system configuration sets `core.autocrlf true` and
  `core.symlinks true`, and Developer Mode is on, so `actions/checkout` writes
  text files with CRLF line endings and symbolic links as links.  To keep the
  committed line endings, run `git config --global core.autocrlf false` before
  checkout, or commit a `.gitattributes` with `* -text`.  Check with
  `git ls-files --eol`, since `grep $'\r$'` in Git Bash matches every line.
- Git Bash rewrites arguments that look like POSIX paths for native
  programs: `cmd /c echo /usr/bin` starts an interactive `cmd`, and
  `cmd //c echo /usr/bin` prints `C:/Program Files/Git/usr/bin`.  Set
  `MSYS_NO_PATHCONV=1` to pass arguments unchanged.  Git Bash's `ln -s`
  copies the file unless `MSYS=winsymlinks:nativestrict` is set.
- Python writes to a pipe in cp1252 and raises `UnicodeEncodeError` on
  characters outside it; set `PYTHONUTF8=1`.
- `TEMP` is the 8.3 short path `C:\Users\RUNNER~1\AppData\Local\Temp`, which
  Git Bash shows as `/tmp`, so resolve paths before comparing them.
- The workspace is on `D:`, which has more free space than `C:`; aarch64 has
  only `C:`.
- On aarch64, Git Bash runs as amd64 under emulation, while PowerShell,
  Python, and Go run natively, and Defender real-time protection is on.
- Bash's `time` reports no processor time for native programs.
- Runners have no GPU, so programs that draw through Direct3D get WARP,
  Microsoft's software rasterizer, which can be far slower than a program's
  own CPU renderer.  Runners of one label differ a lot in speed (one drew 40
  frames a second where another drew 3), so judge timing over several runs.

## Prompts over the desktop

- On aarch64, a privacy settings prompt has covered the desktop;
  `Stop-Process -Name WWAHost` closes it but opens the Start menu, which
  Escape closes.
- On aarch64, a prompt to update WSL opens by itself in Windows Terminal, with
  a title that holds `wsl.exe`, takes the keyboard, and can come back at any
  time.  Close it by posting `WM_CLOSE` to every window whose title holds
  `wsl.exe`, before starting the program and before each key sent to it.
- On aarch64, a program that listens on the network raises a Windows Security
  prompt that UI Automation cannot see and that takes the keyboard; only a
  mouse click on Allow answered it.

## Driving the GUI

- `Start-Process explorer.exe -ArgumentList <program>` starts a program as a
  double click does, with Explorer as its parent.  `windows-latest` opens
  consoles in Windows Terminal, which sets `WT_SESSION`.
- To type into a console, start `cmd.exe /k "title <name>"`, find its window
  by title, call `SetForegroundWindow`, and send keys with `SendKeys`.
- `(New-Object -ComObject Shell.Application).MinimizeAll()` clears the
  runner's own windows from the desktop first.

## Screenshots and videos

Windows runners show a 1024x768 desktop, which `ffmpeg` captures after
`choco install ffmpeg -y`:

```sh
ffmpeg -f gdigrab -i desktop -frames:v 1 screenshot.png
ffmpeg -f gdigrab -framerate 15 -t 5 -i desktop -pix_fmt yuv420p video.mp4
```

For a recording that runs beside the test, start `ffmpeg` from the test
script with `-t` and write MKV: an MP4 whose recorder the end of the job cuts
off has no index, and nothing reads it.
