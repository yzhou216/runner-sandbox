#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Makes the sounds and the show of the sync check in DIRECTORY: click.flac, a
# mono 3 kHz burst of 20 ms at 0.8 that starts 0.1 s into 2 s of silence;
# train.flac, 15 such bursts one second apart; cal.wav for the calibration; and
# sync.cinq.toml, whose cues 1 to 20 play click.flac on House and Booth and
# whose cue 21 plays train.flac on House alone
#
# Usage: make-show.sh DIRECTORY, with ffmpeg on PATH
set -euo pipefail
dir=$1
mkdir -p "$dir"
make() { ffmpeg -nostdin -hide_banner -loglevel error -y "$@"; }
make -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=2" -ac 1 -c:a flac "$dir/click.flac"
make -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*gte(t,0.1)*lt(mod(t-0.1,1),0.02)':s=48000:d=15" -ac 1 -c:a flac "$dir/train.flac"
make -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=0.5" -ac 2 "$dir/cal.wav"
make -f lavfi -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=0.5" -ac 1 "$dir/cal-mono.wav"
{
  cat << TOML
[[output]]
name = "House"
device = "alsa:house"
channels = "1-2"

[[output]]
name = "Booth"
device = "alsa:booth"
channels = "1-2"

[[list]]
name = "Sync"
TOML
  for n in $(seq 20); do
    cat << TOML

[[list.cue]]
id = $n
number = "$n"
kind = "audio"
name = "Click $n"
file = "click.flac"
[list.cue.sends]
House = 0.0
Booth = 0.0
TOML
  done
  cat << TOML

[[list.cue]]
id = 21
number = "21"
kind = "audio"
name = "Train"
file = "train.flac"
[list.cue.sends]
House = 0.0
TOML
} > "$dir/sync.cinq.toml"
