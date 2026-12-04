<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GNU/Linux runners

## X11 programs

GNU/Linux runners have no display but have `Xvfb`.  Start it in the
background, where it outlives the step, and capture it with `ffmpeg`, which
apt installs in under a minute:

```sh
Xvfb :99 -screen 0 1280x800x24 &
echo DISPLAY=:99 >> "$GITHUB_ENV"
sudo apt-get update && sudo apt-get install -y ffmpeg
ffmpeg -f x11grab -video_size 1280x800 -i :99 -frames:v 1 screenshot.png
ffmpeg -f x11grab -video_size 1280x800 -framerate 15 -t 5 -i :99 \
  -pix_fmt yuv420p video.mp4
```

## Wayland programs

A Wayland-only program runs in a headless sway with the pixman renderer and
its own runtime directory.  Nixpkgs has `sway`, `wtype`, `grim`, and
`wf-recorder`:

```sh
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR WLR_BACKENDS=headless WLR_RENDERER=pixman \
  WLR_LIBINPUT_NO_DEVICES=1
chmod 700 "$XDG_RUNTIME_DIR"
unset WAYLAND_DISPLAY DISPLAY SWAYSOCK
printf 'output HEADLESS-1 resolution 1280x800\n' > sway.config
sway -c sway.config > sway.log 2>&1 &
until WAYLAND_DISPLAY=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 \
  -name 'wayland-[0-9]' -printf '%f' -quit) && [ -n "$WAYLAND_DISPLAY" ]; do
  sleep 0.1
done
SWAYSOCK=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'sway-ipc.*.sock')
export WAYLAND_DISPLAY SWAYSOCK
until swaymsg -t get_version > /dev/null 2>&1; do sleep 0.5; done
grim screenshot.png
timeout -s INT 5 wf-recorder -D -f video.mp4 || [ $? -eq 124 ]
```

- `timeout` exits 124 when it stops the recorder, which the last line
  accepts.
- Right after sway starts, `swaymsg` can take longer than its 3-second limit
  to answer, hence the last loop.
- `wtype` drops keys sent right after it uploads its keymap, so pass
  `-s 300` to wait first.  It types a space between arguments, so pass a
  sequence such as `gg` as one argument.  Focus the window first with
  `swaymsg '[app_id="<id>"] focus'`.
- `wf-recorder` records only changed frames unless given `-D`.
- `swaymsg create_output` adds a second output, `HEADLESS-2`, which a rule
  such as `for_window [title="<title>"] move container to output HEADLESS-2`
  fills and `wf-recorder -o HEADLESS-2` records.  `swaymsg -t get_tree`
  reports `fullscreen_mode` a moment after the key that changes it.
- Programs from Nixpkgs find no fonts on Ubuntu.  Point `FONTCONFIG_FILE` at a
  configuration whose `<dir>` names a font package, such as the `share/fonts`
  of `nixpkgs#dejavu_fonts`.
- `wlrctl` exits before a program can use the virtual pointer it creates; a
  small helper that holds the pointer open can click and scroll, such as
  `keys/vptr.c` on branch `cinq/2026-11-15-vim-keys`.
- river, another wlroots compositor, starts headless with the same
  variables (`river -no-xwayland -c <init>`).  Keep `XDG_RUNTIME_DIR`
  short, as `mktemp -d` makes it: compositors put their sockets there, and
  a socket's path is limited to 108 bytes.

## Sound

Runners have no sound card.  A PulseAudio server of the job's own with a null
sink takes a program's sound, and recording the sink's monitor shows what
played:

```sh
pulseaudio -n --daemonize=yes --exit-idle-time=-1 --realtime=no \
  --high-priority=no -L module-native-protocol-unix
until pactl info > /dev/null 2>&1; do sleep 0.2; done
pactl load-module module-null-sink sink_name=out rate=48000 channels=2
printf 'pcm.!default { type pulse }\nctl.!default { type pulse }\n' \
  > ~/.asoundrc
parecord -d out.monitor --file-format=wav sound.wav &
```

- `parecord` starts recording 1 to 2 seconds after launch (1.5 on
  `ubuntu-latest`, 1.7 on a RISE runner), so align recordings by a sound at a
  known moment.  Delay a recording in `ffmpeg` with `adelay=<ms>:all=1`;
  `-itsoffset` on an input shifted the whole output instead.
  `ffmpeg -af volumedetect` tells silence from sound.
- For two devices, use two null sinks and ALSA PCMs of `type pulse` with
  `device <sink>` and `hint { show on description "<name>" }`, which ALSA's
  device lists show.
- PulseAudio moves the streams of an unloaded sink to another sink.  To take
  a device from a playing program, run that sink on its own PulseAudio server
  (`PULSE_RUNTIME_PATH` and its own socket) and kill that server.
- ALSA's null PCM (`pcm.!default { type null }`) silences the errors of a
  program that finds no card, but it never blocks, so a program writing to it
  can keep a core busy.  Measure processor use without it.

## Containers

- Container images of Ubuntu and Arch Linux leave out manual pages, and
  sway in Fedora and Arch Linux images needs `docker run --cap-add=SYS_NICE`.
- Alpine's `tar` is BusyBox's, which lacks `--null`.
- openSUSE images lack `/run/tmux`, where their tmux puts its sockets, so
  set `TMUX_TMPDIR`.  ShellCheck there prints
  `get_mempolicy: Operation not permitted` unless docker runs with
  `--security-opt seccomp=unconfined`.
- In Ubuntu 24.04, installing `neovim` points the `vim` and `vi`
  alternatives at Neovim, which Debian 13 does not do; run `vim.basic` for
  Vim.  That Vim, 9.1.0016, predates 9.1.0327, from which Vim reads
  `~/.config/vim`.

## NixOS VM tests

- The NixOS test driver runs each command under `set -euo pipefail`, so a
  probe such as `timeout 2 evtest DEV | grep -q TEXT` fails whenever
  `timeout` stops evtest, whatever grep finds.  Write
  `(timeout 2 evtest DEV || true) | grep -q TEXT`.
- QEMU sends the keys of QMP `input-send-event` to the keyboard activated
  last among those not bound to a console.  To test two keyboards in one VM,
  bind a USB keyboard to a second display and send its keys with
  `device: seat1`; keys sent without `device` go to the PS/2 keyboard.
  QEMU ignores a wrong `display` without an error, so check in the guest,
  for example with evtest, which keyboard gets which keys.

  ```sh
  qemu-system-x86_64 ... -device qemu-xhci \
    -device bochs-display,id=seat1 -device usb-kbd,display=seat1
  ```

## A home of the job's own

GNU/Linux runners set `XDG_CONFIG_HOME` to `/home/runner/.config`, so a job
that points `HOME` at a test directory must point `XDG_CONFIG_HOME` there
too.  Programs that read `XDG_CONFIG_HOME` first, such as LibreWolf looking
for `librewolf.overrides.cfg`, otherwise keep using the runner's own
configuration:

```sh
home=$RUNNER_TEMP/home
printf '%s\n' "HOME=$home" "XDG_CONFIG_HOME=$home/.config" >> "$GITHUB_ENV"
```

## Firefox and LibreWolf under geckodriver

- geckodriver refuses the wrapper script that Nixpkgs installs in `bin`
  ("binary is not a Firefox executable").  Give it the program the wrapper
  runs, in `lib/<name>/<name>`, such as `lib/librewolf/librewolf`, which
  starts headless without the wrapper's environment.
- Chrome context, for reading prefs and permissions through `Services`,
  needs `--allow-system-access` on geckodriver itself, such as
  `Service(service_args=["--allow-system-access"])` in Selenium.  Passing
  `-remote-allow-system-access` to the browser as an argument is refused.
- To keep a profile across restarts, pass `-profile <dir>` as a browser
  argument; geckodriver then uses that directory instead of a copy.
