#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs one scripted pass over cinq on the show of 2,000 cues in a headless
# sway session, keys by wtype and the wheel by vptrd, and takes a screenshot
# after each step, as OUT/NN-name.png, with cinq's standard error and a video
#
# Usage: drive.sh SHOW FONTS OUT, with cinq, sway, wtype, vptrd, grim, and
# wf-recorder on PATH
set -uo pipefail

show=$(readlink -f "$1")
fonts=$2
out=$(mkdir -p "$3" && readlink -f "$3")
work=$(mktemp -d)

export HOME=$work/home XDG_RUNTIME_DIR=$work/run XDG_CONFIG_HOME=$work/home/config XDG_STATE_HOME=$work/home/state FONTCONFIG_FILE=$work/fonts.conf
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
export ICED_BACKEND=tiny-skia
unset WAYLAND_DISPLAY DISPLAY SWAYSOCK
mkdir -p "$HOME" "$XDG_CONFIG_HOME/cinq" "$XDG_STATE_HOME"
printf 'keymap = "vi"\n' > "$XDG_CONFIG_HOME/cinq/config.toml"
mkdir -m 700 "$XDG_RUNTIME_DIR"
{
  printf '<?xml version="1.0"?><fontconfig>'
  for dir in $fonts; do printf '<dir>%s</dir>' "$dir"; done
  printf '<cachedir>%s/fc</cachedir></fontconfig>\n' "$work"
} > "$FONTCONFIG_FILE"
cat > "$work/sway.config" <<'CONF'
output HEADLESS-1 resolution 1280x800
for_window [app_id="cinq"] floating enable, resize set 1200 780, move position center
CONF
printf 'pcm.!default { type null }\nctl.!default { type null }\n' > "$HOME/.asoundrc"
cp "$show" "$work/show.cinq.toml"

sway -c "$work/sway.config" > "$out/sway.log" 2>&1 &
sway_pid=$!
for _ in $(seq 100); do
  socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'wayland-[0-9]' -printf '%f\n' | head -1)
  [ -n "$socket" ] && break
  sleep 0.1
done
export WAYLAND_DISPLAY=$socket
SWAYSOCK=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'sway-ipc.*.sock' | head -1)
export SWAYSOCK
until swaymsg -t get_version > /dev/null 2>&1; do sleep 0.5; done

# The pointer exists before cinq starts, so that cinq finds it on the seat
mkfifo "$work/ptr"
vptrd 1280 800 < "$work/ptr" > "$out/vptrd.log" 2>&1 &
ptr_pid=$!
exec 3> "$work/ptr"
sleep 2

cinq --config-dir "$work/home/config/cinq" "$work/show.cinq.toml" 2> "$out/cinq.err" &
cinq_pid=$!
rec_pid=
cleanup() {
  exec 3>&- || true
  kill "$rec_pid" "$cinq_pid" "$ptr_pid" "$sway_pid" 2> /dev/null || true
  wait 2> /dev/null || true
  rm -rf "$work"
}
trap cleanup EXIT
sleep 10
swaymsg -q '[app_id="cinq"] focus'
wf-recorder -D -r 10 -f "$out/pass.mp4" > "$out/recorder.log" 2>&1 &
rec_pid=$!
sleep 1

n=0
shot() {
  n=$((n + 1))
  local name
  name=$(printf '%02d-%s' "$n" "$1")
  sleep 1.5
  grim "$out/$name.png" || true
  echo "$(date +%s.%N) $name" >> "$out/steps.txt"
}
focus() { swaymsg -q '[app_id="cinq"] focus'; sleep 0.3; }
# key NAME WTYPE-ARGUMENT...: types, then takes the shot
key() {
  local name=$1
  shift
  focus
  wtype -s 300 -d 80 "$@"
  shot "$name"
}
ptr() { printf '%s\n' "$@" >&3; sleep 0.5; }
wheel() {
  local name=$1 count=$2
  ptr "move 450 400"
  ptr "wheel $count"
  shot "$name"
}
size() {
  swaymsg -q "[app_id=\"cinq\"] resize set $2 $3, move position center"
  shot "$1"
}

shot start
key j3 jjj
key k2 kk
key pagedown -k Next
key pagedown2 -k Next
key pageup -k Prior
key G G
key gg gg
wheel wheel-down8 8
key pagedown-after-wheel -k Next
wheel wheel-up6 -6
key H H
key M M
key L L
key zz zz
wheel wheel-down5 5
key M-after-wheel M
ptr "move 450 300" "click left"
shot click-row
key pagedown-after-click -k Next
wheel wheel-down12 12
key L-after-wheel L
key zM zM
key zR zR
key search /needle
key search-enter -k Return
key n n
key n2 n
key f f
key hint-leave -k BackSpace
key S S
key typed-name "A much longer name for this cue that is sure to wrap over several lines of the cue table"
key name-enter -k Return
size narrower 520 700
key j-narrow j
key pagedown-narrow -k Next
size wider 1270 790
key k-wide k
key pagedown-wide -k Next
wheel wheel-up-wide -10
key pageup-after-wheel -k Prior
key G-end G
key gg-end gg
