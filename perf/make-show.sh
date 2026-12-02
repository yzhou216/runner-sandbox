#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Makes the sounds and a show of 5000 cues in DIRECTORY: click.flac, a mono
# 3 kHz burst of 20 ms that starts 0.1 s into 2 s of silence, and perf.cinq.toml.
# Cues 1 to 50 play click.flac on House and Booth, one to a GO.  Cue 51 is a
# memo that starts a chain: every cue from 51 on continues 0.1 s after it fires.
# From cue 52 on, blocks of ten cues: a group of three sounds (one on House,
# one on both, one on House), a sound on both, a sound on House with a fade
# cue after it, a sound on both with a fade cue after it, and a memo.
#
# Usage: make-show.sh DIRECTORY, with ffmpeg and gawk on PATH
set -euo pipefail
dir=$1
mkdir -p "$dir"
ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi \
  -i "aevalsrc='0.8*sin(2*PI*3000*t)*between(t,0.1,0.12)':s=48000:d=2" -ac 1 -c:a flac "$dir/click.flac"
gawk -v COUNT="${COUNT:-5000}" 'BEGIN {
  print "[[output]]\nname = \"House\"\ndevice = \"alsa:house\"\nchannels = \"1-2\"\n"
  print "[[output]]\nname = \"Booth\"\ndevice = \"alsa:booth\"\nchannels = \"1-2\"\n"
  print "[[list]]\nname = \"Perf\""
  for (id = 1; id <= COUNT; id++) {
    kind = "audio"; name = "Click " id; both = 1; depth = 0; target = 0; chain = id >= 51
    if (id == 51) { kind = "memo"; name = "Start" }
    else if (id > 51) {
      k = (id - 52) % 10
      if (k == 0) { kind = "group"; name = "Group " id }
      else if (k == 1) { depth = 1; both = 0 }
      else if (k == 2) { depth = 1 }
      else if (k == 3) { depth = 1; both = 0 }
      else if (k == 5) { both = 0 }
      else if (k == 6) { kind = "fade"; target = id - 1 }
      else if (k == 8) { kind = "fade"; target = id - 1 }
      else if (k == 9) { kind = "memo" }
    }
    printf "\n[[list.cue]]\nid = %d\nnumber = \"%d\"\nkind = \"%s\"\nname = \"%s\"\n", id, id, kind, name
    if (kind == "audio") printf "file = \"click.flac\"\n"
    if (depth) printf "depth = %d\n", depth
    if (target) printf "target = %d\nduration = 0.3\nlevel = -20.0\n", target
    if (chain && depth == 0) printf "post_wait = 0.1\nadvance = \"continue\"\n"
    if (kind == "audio") { printf "[list.cue.sends]\nHouse = 0.0\n"; if (both) printf "Booth = 0.0\n" }
  }
}' > "$dir/perf.cinq.toml"
