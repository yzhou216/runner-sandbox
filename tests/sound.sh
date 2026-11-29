#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
set -euxo pipefail
# The sound block of platforms/linux.md, verbatim
pulseaudio -n --daemonize=yes --exit-idle-time=-1 --realtime=no \
  --high-priority=no -L module-native-protocol-unix
until pactl info > /dev/null 2>&1; do sleep 0.2; done
pactl load-module module-null-sink sink_name=out rate=48000 channels=2
printf 'pcm.!default { type pulse }\nctl.!default { type pulse }\n' \
  > ~/.asoundrc
parecord -d out.monitor --file-format=wav sound.wav &
# Checks: a tone through ALSA's default reaches the recording
recorder=$!
ffmpeg -loglevel error -f lavfi -i sine=frequency=440:duration=3 tone.wav
aplay -q tone.wav
sleep 1
kill -INT "$recorder"
sleep 1
mean=$(ffmpeg -i sound.wav -af volumedetect -f null - 2>&1 | sed -n 's/.*mean_volume: \(-*[0-9.]*\) dB/\1/p')
echo "mean volume $mean dB"
awk -v m="$mean" 'BEGIN { exit !(m > -40) }'
