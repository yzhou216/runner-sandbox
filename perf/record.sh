#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Plays cinq through the show of make-show.sh in a headless sway session, in a
# PulseAudio server of its own with a null sink for House and one for Booth, in
# two parts: 50 GOs by OSC /go, 3 s apart, whose onsets on both sinks two
# recorders take (the wall time of each OSC message goes to go.txt, and that of
# the end of each recording to stop.txt), and then one GO that starts the chain
# of the rest of the show, while the memory and the threads of cinq are sampled
# every second into samples.tsv.  Idle samples before the first GO go there too.
#
# Usage: record.sh CINQ OUT PLAYSECONDS, with sway, swaymsg, grim, pulseaudio,
# pactl, parecord, ffmpeg, and gawk on PATH, ALSA_PLUGIN_DIR naming the
# directory of the pulse plugin of ALSA, and CINQ the program
set -euo pipefail

here=$(dirname "$(readlink -f "$0")")
cinq=$(readlink -f "$1")
out=$(mkdir -p "$2" && readlink -f "$2")
play=$3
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

shot() { grim -o HEADLESS-1 "$out/$1.png"; }
osc() { printf '%s\0,\0\0\0' "$1" > /dev/udp/127.0.0.1/53000; }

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
bash "$here/make-show.sh" "$show"
cp "$show/perf.cinq.toml" "$out/"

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

printf 'rec\t%s\n' "$EPOCHREALTIME" > "$out/start.txt"
for sink in house booth; do
  parecord -d "$sink.monitor" --rate=48000 --channels=2 --file-format=wav "$out/$sink.wav" &
  recorders+=("$!")
done
sleep 2
# Eight calibration clicks on both sinks, which align the recordings
ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=0.5" -ac 2 "$show/cal.wav"
for _ in $(seq 8); do
  paplay -d house "$show/cal.wav" &
  paplay -d booth "$show/cal.wav" &
  wait -n; wait -n
  sleep 1
done
sleep 1

# Starts cinq on the show, at the time of the start in start.txt, until its window stands
started=$EPOCHREALTIME
(cd "$show" && exec "$cinq" perf.cinq.toml >> "$out/cinq.log" 2>&1) &
pid=$!
echo "start $started" >> "$out/start.txt"
# Sampled every second: time, resident set (kB), peak resident set (kB), threads, and open file descriptors
sample() {
  gawk -v t="$EPOCHREALTIME" '/^VmRSS:/ { r = $2 } /^VmHWM:/ { h = $2 } /^Threads:/ { n = $2 } END { printf "%s\t%s\t%s\t%s\t", t, r, h, n }' "/proc/$pid/status"
  find "/proc/$pid/fd" -mindepth 1 2> /dev/null | wc -l
}
for _ in $(seq 150); do
  [ -n "$(swaymsg -t get_tree 2> /dev/null | grep "perf.cinq.toml - cinq")" ] && break
  sleep 0.2
done
echo "window $EPOCHREALTIME" >> "$out/start.txt"
sleep 3
# Idle samples before the first GO
for _ in $(seq 10); do
  { printf 'idle\t'; sample; } >> "$out/samples.tsv"
  sleep 1
done
swaymsg -q '[title="^perf.cinq.toml - cinq$"] focus' || true
shot start
# 50 GOs, each on both devices, 3 s apart, sampled in between
for i in $(seq 50); do
  printf '%s\t%s\n' "$i" "$EPOCHREALTIME" >> "$out/go.txt"
  osc /go
  sleep 1
  { printf 'go\t'; sample; } >> "$out/samples.tsv"
  sleep 2
done
# The 51st GO starts the chain of the rest of the show
printf 'chain\t%s\n' "$EPOCHREALTIME" >> "$out/go.txt"
osc /go
end=$((SECONDS + play))
mid=$((SECONDS + play / 2))
shotted=''
while [ "$SECONDS" -lt "$end" ]; do
  { printf 'play\t'; sample; } >> "$out/samples.tsv"
  if [ -z "$shotted" ] && [ "$SECONDS" -ge "$mid" ]; then shot play; shotted=1; fi
  sleep 0.25
done
shot end
kill "$pid" 2> /dev/null || true
wait "$pid" 2> /dev/null || true
pid=''
sleep 1
for r in "${recorders[@]}"; do
  printf '%s\t%s\n' "$r" "$EPOCHREALTIME" >> "$out/stop.txt"
done
kill -INT "${recorders[@]}" 2> /dev/null || true
wait "${recorders[@]}" 2> /dev/null || true
recorders=()
