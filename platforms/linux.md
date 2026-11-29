<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GNU/Linux runners

## X11 programs

GNU/Linux runners have no display, but have `Xvfb`.  Start it in the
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

A program that speaks only Wayland runs in a headless sway with the pixman
renderer, in a runtime directory of its own.  Nixpkgs has `sway`, `wtype`,
`grim`, and `wf-recorder`:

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

- `timeout` exits with 124 when it stops the recorder, which the last line
  takes as success.
- Right after sway starts, `swaymsg` can take longer than its own limit of
  3 seconds to answer, hence the last loop.
- `wtype` drops keys sent right after it uploads its keymap, so give it
  `-s 300` to wait first.  It types a space between its arguments, so pass a
  sequence such as `gg` as one argument.  Focus the window first, with
  `swaymsg '[app_id="<id>"] focus'`.
- `wf-recorder` records only frames that change unless given `-D`.
- `swaymsg create_output` adds a second output, `HEADLESS-2`, which a rule
  such as `for_window [title="<title>"] move container to output HEADLESS-2`
  fills and `wf-recorder -o HEADLESS-2` records.  The `fullscreen_mode` that
  `swaymsg -t get_tree` reports lags a key by a moment.
- Programs from Nixpkgs find no fonts on Ubuntu.  Point `FONTCONFIG_FILE` at a
  configuration whose `<dir>` names a font package, such as the `share/fonts`
  of `nixpkgs#dejavu_fonts`.
- `wlrctl` exits before a program can use the virtual pointer it creates; a
  small helper that holds the pointer open clicks and scrolls, such as
  `keys/vptr.c` on branch `cinq/2026-11-15-vim-keys`.

## Sound

Runners have no sound card.  A PulseAudio server of the job's own with a null
sink takes a program's sound, and a recording of the sink's monitor shows what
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

- `parecord` begins to record 1 to 2 seconds after it starts (1.5 on
  `ubuntu-latest`, 1.7 on a RISE runner), so line recordings up by a sound
  whose moment is known.  Delay a recording in `ffmpeg` with
  `adelay=<ms>:all=1`; `-itsoffset` on an input moved the start of the whole
  output instead.  `ffmpeg -af volumedetect` tells silence from sound.
- Two devices come from two null sinks and ALSA PCMs of `type pulse` with
  `device <sink>` and `hint { show on description "<name>" }`, which ALSA's
  device lists then show.
- PulseAudio moves the streams of an unloaded sink to another sink.  To take
  a device away from a program that plays, run that sink on a PulseAudio
  server of its own (`PULSE_RUNTIME_PATH` and a socket of its own) and kill
  that server.
- ALSA's null PCM (`pcm.!default { type null }`) silences the errors of a
  program that finds no card, but it never blocks, so a program that writes to
  it can keep a processor core busy.  Measure processor use without it.

## Containers

Container images of Ubuntu and Arch Linux leave out manual pages, and sway in
Fedora and Arch Linux images needs `docker run --cap-add=SYS_NICE`.
