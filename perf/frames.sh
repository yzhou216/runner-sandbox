#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs cinq, which logs the time of each phase of its frames to standard
# error as `T <epoch> <phase> <microseconds>`, on a show of COUNT cues in a
# headless sway session with two null sinks, and marks the phases of what it
# does in phases.tsv: idle, typing, playing (a chain of cues from cue 51 on),
# and typing while it plays.  perf samples the interface thread in each.
#
# Usage: frames.sh CINQ OUT COUNT, with sway, swaymsg, wtype, grim, pulseaudio,
# pactl, ffmpeg, gawk, and perf on PATH
set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
cinq=$(readlink -f "$1")
out=$(mkdir -p "$2" && readlink -f "$2")
count=$3
work=$(mktemp -d)
show=$work/show
pid="" sway="" sampler=""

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
  [ -n "$sway" ] && { swaymsg exit > /dev/null 2>&1 || kill "$sway" 2> /dev/null || true; }
  pulseaudio --kill 2> /dev/null || true
}
trap cleanup EXIT

osc() { printf '%s\0,\0\0\0' "$1" > /dev/udp/127.0.0.1/53000; }
mark() { printf '%s\t%s\n' "$1" "$EPOCHREALTIME" >> "$out/phases.tsv"; }
# Samples the interface thread of cinq for SECONDS seconds, into perf-NAME.data
sampling() { perf record -q -F 1999 --call-graph fp -t "$pid" -o "$out/perf-$1.data" -- sleep "$2" 2> "$out/perf-$1.err" & sampler=$!; }
type_in() { wtype -s 300 -d "${2:-70}" "$1"; }

pulseaudio -n --daemonize=yes --exit-idle-time=-1 --realtime=no --high-priority=no \
  --log-target=file:"$out/pulse.log" -L module-native-protocol-unix
for _ in $(seq 100); do
  pactl info > /dev/null 2>&1 && break
  sleep 0.1
done
for sink in house booth; do
  pactl load-module module-null-sink sink_name=$sink rate=48000 channels=2 > /dev/null
done
printf 'osc_listen = "127.0.0.1:53000"\nready_ahead = 10\n\n[keys]\ngo = ["Space", "F9"]\npanic = ["Escape", "F10"]\n' > "$XDG_CONFIG_HOME/cinq/config.toml"
COUNT=$count bash "$here/make-show.sh" "$show"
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
printf 'output HEADLESS-1 mode 1280x800 position 0 0 bg #000000 solid_color\ndefault_border none\nfocus_on_window_activation none\n' > "$work/sway.config"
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

(cd "$show" && exec "$cinq" perf.cinq.toml > "$out/cinq.out" 2> "$out/cinq.log") &
pid=$!
for _ in $(seq 150); do
  [ -n "$(swaymsg -t get_tree 2> /dev/null | grep "perf.cinq.toml - cinq")" ] && break
  sleep 0.2
done
sleep 3
swaymsg -q '[title="^perf.cinq.toml - cinq$"] focus' || true
sleep 1
grim "$out/start.png"

mark idle-begin
sampling idle 12
sleep 12
mark idle-end

mark typing-begin
sampling typing 10
type_in '/' 300
type_in 'Click 7' 150
sleep 1
wtype -k Escape
type_in 'jjjjjjjjjjjjjjjjjjjjkkkkkkkkkkkkkkkkkkkk' 100
sleep 1
mark typing-end
wait "$sampler"
grim "$out/typed.png"

# 51 GOs, the last of which starts the chain of the rest of the show
mark go-begin
for _ in $(seq 51); do
  osc /go
  sleep 0.3
done
mark go-end
mark play-begin
sleep 5
sampling play 12
sleep 12
mark play-end
grim "$out/play.png"

mark playtyping-begin
sampling playtyping 12
type_in '/' 300
type_in 'Click 9' 200
sleep 1
wtype -k Escape
type_in 'jjjjjjjjjjjjjjjjkkkkkkkkkkkkkkkk' 150
sleep 1
mark playtyping-end
wait "$sampler"
grim "$out/playtyped.png"
for phase in idle typing play playtyping; do
  perf report -i "$out/perf-$phase.data" --children --stdio -g none --percent-limit 0.7 --no-demangle > "$out/perf-$phase.children.txt" 2> /dev/null || true
  perf report -i "$out/perf-$phase.data" --no-children --stdio -g none --percent-limit 0.7 > "$out/perf-$phase.self.txt" 2> /dev/null || true
done
kill "$pid" 2> /dev/null || true
wait "$pid" 2> /dev/null || true
pid=''
