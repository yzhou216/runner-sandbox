#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks which channel of one null sink each ALSA route device of audiosync/record.sh
# reaches, and how long aplay takes on it
set -euo pipefail
out=$1
mkdir -p "$out"
work=$(mktemp -d)
export HOME=$work/home XDG_RUNTIME_DIR=$work/run
mkdir -p "$HOME"; mkdir -m 700 "$XDG_RUNTIME_DIR"
pulseaudio -n --daemonize=yes --exit-idle-time=-1 --realtime=no --high-priority=no -L module-native-protocol-unix
for _ in $(seq 100); do pactl info > /dev/null 2>&1 && break; sleep 0.1; done
pactl load-module module-null-sink sink_name=mix rate=48000 channels=2 > /dev/null
# Reuse the device definitions of record.sh
sed -n '/^asoundrc_channels() {/,/^RC$/p' "$(dirname "$0")/../audiosync/record.sh" > "$work/fn.sh"; echo '}' >> "$work/fn.sh"
. "$work/fn.sh"
asoundrc_channels
cat "$HOME/.asoundrc" > "$out/asoundrc"
ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)|0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=1" "$work/st.wav"
ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=1" -ac 1 "$work/mono.wav"
parecord -d mix.monitor --rate=48000 --channels=2 --file-format=wav "$out/mix.wav" &
rec=$!
sleep 3
for step in "house st" "booth st" "house mono" "booth mono"; do
  set -- $step
  s=$(date +%s.%N)
  aplay -D "$1" "$work/${2}.wav" > "$out/aplay-$1-$2.log" 2>&1 || echo failed >> "$out/aplay-$1-$2.log"
  e=$(date +%s.%N)
  printf '%s %s: aplay took %.2f s\n' "$1" "$2" "$(echo "$e - $s" | bc)" | tee -a "$out/steps.txt"
  sleep 2
done
kill -INT $rec; wait $rec || true
for ch in 0 1; do
  echo "channel $ch onsets:"
  ffmpeg -nostdin -hide_banner -nostats -i "$out/mix.wav" -af "pan=mono|c0=c$ch,silencedetect=n=-35dB:d=0.4" -f null - 2>&1 | grep silence_end | tee -a "$out/onsets.txt"
done
pulseaudio --kill
