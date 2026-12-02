#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Makes MP4 files with ffmpeg, a plain encode and a stream-copy trim, and
# compares where ffmpeg and cinq start their pictures and sounds
set -euo pipefail
out=$PWD/proof; mkdir -p "$out"
ffmpeg -v error -y -f lavfi -i testsrc2=size=320x240:rate=30:duration=6 \
  -f lavfi -i sine=frequency=440:sample_rate=44100:duration=6 \
  -c:v libx264 -profile:v main -bf 2 -g 30 -pix_fmt yuv420p -c:a aac -ac 2 "$out/plain.mp4"
ffmpeg -v error -y -ss 2.5 -i "$out/plain.mp4" -c copy "$out/trim.mp4"
for name in plain trim; do
  f=$out/$name.mp4
  echo "== $name"
  ffprobe -v error -show_entries stream=codec_type,start_time,duration -of compact "$f"
  ffprobe -v error -ignore_editlist 1 -show_entries stream=codec_type,start_time,duration -of compact "$f" | sed 's/^/no edit list: /'
  ffprobe -v error -select_streams v:0 -show_entries frame=pkt_pos,pts_time -of csv=p=0 \
    -read_intervals '%+5' "$f" | sed -n 1p | tee "$out/$name.first"
  ffmpeg -v error -y -i "$f" -map 0:a:0 -ac 1 -f f32le "$out/$name.with"
  ffmpeg -v error -y -ignore_editlist 1 -i "$f" -map 0:a:0 -ac 1 -f f32le "$out/$name.without"
  pos=$(cut -d, -f2 "$out/$name.first")
  (cd cinq && PROOF_FILE=$out/$name.mp4 PROOF_PICTURE_POS=$pos PROOF_WITH=$out/$name.with \
    PROOF_WITHOUT=$out/$name.without \
    nix develop -c cargo test proof_ -- --nocapture --test-threads=1 2>&1 | command grep -E "^PROOF|test result|panicked|error" )
done
