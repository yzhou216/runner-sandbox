#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Plays cinq through the sync check twice in a headless sway session, in a
# PulseAudio server of its own.  Mode "sinks" gives House and Booth a null sink
# each, which two recorders take at once, and puts eight calibration clicks
# on both sinks first.  Mode "channels" plays the devices into mono remap sinks, which feed the left and
# right channel of one null sink, "mix", which one recorder takes, so that
# the offset between the devices is exact to the sample.  In each mode GO is
# an OSC /go, sent 20 times 3 s apart, and then a 21st GO starts a cue that
# plays on House alone, after which the send to Booth is typed into the Levels
# tab, which makes Booth join while the cue plays.
#
# Usage: record.sh CINQ OUT, with sway, swaymsg, wtype, grim, pulseaudio, pactl,
# paplay, parecord, and ffmpeg on PATH, ALSA_PLUGIN_DIR naming the directory of
# the pulse plugin of ALSA, and CINQ the program
set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
cinq=$(readlink -f "$1")
out=$(mkdir -p "$2" && readlink -f "$2")
work=$(mktemp -d)
show=$work/show
pid='' sway='' recorders=()

export HOME=$work/home XDG_RUNTIME_DIR=$work/run XDG_CONFIG_HOME=$work/home/.config
export XDG_STATE_HOME=$work/home/.state
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
export ICED_BACKEND=tiny-skia
unset WAYLAND_DISPLAY DISPLAY SWAYSOCK DBUS_SESSION_BUS_ADDRESS PULSE_SERVER
unset XDG_DATA_HOME XDG_CACHE_HOME
mkdir -p "$HOME" "$XDG_CONFIG_HOME/cinq"
mkdir -m 700 "$XDG_RUNTIME_DIR"
cleanup() {
  [ -n "$pid" ] && kill "$pid" 2> /dev/null || true
  [ "${#recorders[@]}" -gt 0 ] && kill -INT "${recorders[@]}" 2> /dev/null || true
  [ -n "$sway" ] && { swaymsg exit > /dev/null 2>&1 || kill "$sway" 2> /dev/null || true; }
  pulseaudio --kill 2> /dev/null || true
}
trap cleanup EXIT

key() { wtype -s 300 "$@"; }
ctrl() { wtype -s 300 -M ctrl -k "$1" -m ctrl; }
shot() { grim -o HEADLESS-1 "$out/$1.png"; }
# One OSC message with no arguments, to cinq's listener
osc() { printf '%s\0,\0\0\0' "$1" > /dev/udp/127.0.0.1/53000; }

pulseaudio -n --daemonize=yes --exit-idle-time=-1 --realtime=no --high-priority=no \
  --log-target=file:"$out/pulse.log" -L module-native-protocol-unix
for _ in $(seq 100); do
  pactl info > /dev/null 2>&1 && break
  sleep 0.1
done
for sink in house booth mix; do
  pactl load-module module-null-sink sink_name=$sink rate=48000 channels=2 > /dev/null
done
printf 'osc_listen = "127.0.0.1:53000"\n\n[keys]\ngo = ["Space", "F9"]\npanic = ["Escape", "F10"]\n' > "$XDG_CONFIG_HOME/cinq/config.toml"
bash "$here/make-show.sh" "$show"
cp -r "$show" "$out/show"

asoundrc_sinks() {
  cat > "$HOME/.asoundrc" << RC
pcm.!default { type pulse }
ctl.!default { type pulse }
pcm.house {
  type pulse
  device house
  hint { show on description "House" }
}
pcm.booth {
  type pulse
  device booth
  hint { show on description "Booth" }
}
RC
}
# House is the left channel of the sink mix and Booth the right, each a stream of its own
asoundrc_channels() {
  cat > "$HOME/.asoundrc" << RC
pcm.!default { type pulse }
ctl.!default { type pulse }
pcm.mixpulse {
  type pulse
  device mix
}
pcm.mixplug {
  type plug
  slave.pcm "mixpulse"
}
pcm.houseroute {
  type route
  slave { pcm "mixplug"; channels 2; format S32_LE }
  ttable.0.0 1
  ttable.0.1 0
  ttable.1.0 0
  ttable.1.1 0
}
pcm.boothroute {
  type route
  slave { pcm "mixplug"; channels 2; format S32_LE }
  ttable.0.0 0
  ttable.0.1 0
  ttable.1.0 0
  ttable.1.1 1
}
pcm.house {
  type plug
  slave.pcm "houseroute"
  hint { show on description "House" }
}
pcm.booth {
  type plug
  slave.pcm "boothroute"
  hint { show on description "Booth" }
}
RC
}

cat > "$work/sway.config" << SWAY
output HEADLESS-1 mode 1280x800 position 0 0 bg #000000 solid_color
default_border none
default_floating_border none
focus_on_window_activation none
SWAY
sway -c "$work/sway.config" > "$out/sway.log" 2>&1 &
sway=$!
for _ in $(seq 300); do
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'wayland-[0-9]' -printf '%f\n' | head -1)
  [ -n "$socket" ] && break
  sleep 0.1
done
export WAYLAND_DISPLAY=$socket
SWAYSOCK=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'sway-ipc.*.sock' | head -1)
export SWAYSOCK
until swaymsg -t get_version > /dev/null 2>&1; do sleep 0.5; done
sleep 1

# Plays the calibration click on DEVICE, each straight to a sink in mode sinks and to a channel of mix in mode channels
play() {
  case "$1:$2" in
    sinks:*) paplay -d "$2" "$show/cal.wav" ;;
    channels:house) paplay -d mix --channel-map=front-left "$show/cal-mono.wav" ;;
    channels:booth) paplay -d mix --channel-map=front-right "$show/cal-mono.wav" ;;
  esac
}

# Runs the check in MODE ("sinks" or "channels"), keeping its recordings as MODE-*.wav in OUT
run_mode() {
  local mode=$1 sinks cal
  "asoundrc_$mode"
  rm -rf "$XDG_STATE_HOME/cinq"
  if [ "$mode" = sinks ]; then sinks="house booth" cal="house booth"; else sinks=mix cal="house booth"; fi
  # What ALSA and cinq make of the two devices, kept as evidence
  for dev in house booth; do timeout 40 aplay -D "$dev" "$show/cal.wav" >> "$out/aplay-$mode.log" 2>&1 || echo "aplay $dev failed" >> "$out/aplay-$mode.log"; done
  "$cinq" --audio-devices > "$out/devices-$mode.tsv" 2>&1 || true
  recorders=()
  for sink in $sinks; do
    parecord -d "$sink.monitor" --rate=48000 --channels=2 --file-format=wav "$out/$mode-$sink.wav" &
    recorders+=("$!")
  done
  sleep 3
  if true; then
    for _ in $(seq 8); do
      play "$mode" "${cal% *}" &
      play "$mode" "${cal#* }" &
      wait -n; wait -n
      sleep 1
    done
  fi
  sleep 1
  (cd "$show" && exec "$cinq" sync.cinq.toml >> "$out/cinq-$mode.log" 2>&1) &
  pid=$!
  sleep 8
  swaymsg -q '[title="^sync.cinq.toml - cinq$"] focus' || true
  sleep 1
  shot "$mode-start"
  # GO 1 to 20, each on both devices
  for _ in $(seq 20); do
    osc /go
    sleep 3
  done
  # GO 21 starts the train on House alone, and the send to Booth joins 4 s later
  osc /go
  sleep 4
  key gg
  key jjjjjjjjjjjjjjjjjjjj
  key gtgt
  shot "$mode-before-join"
  for _ in 1 2 3; do key -k Tab; done
  ctrl a
  key -- 0
  key -k Tab
  shot "$mode-after-join"
  sleep 12
  kill "$pid" 2> /dev/null || true
  wait "$pid" 2> /dev/null || true
  pid=''
  sleep 2
  kill -INT "${recorders[@]}" 2> /dev/null || true
  wait "${recorders[@]}" 2> /dev/null || true
  recorders=()
}

run_mode sinks
run_mode channels
pactl list sinks short > "$out/sinks.txt"
