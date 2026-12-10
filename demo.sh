#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Play the milestone-2 game with two browser clients against one server.
#
# Expects the client in milestone-2/site/, a built server, and an X display.
# Opens two Firefox windows side by side, sends each its own keys with
# xdotool, and records the screen into out/two-clients.mp4, with screenshots
# along the way.  Fails unless the server logs two connected clients.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
mkdir -p "$out"

(cd "$root/milestone-2/server" && exec ./../target/debug/server) \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

ffmpeg -loglevel error -f x11grab -video_size 1920x1080 -framerate 15 \
  -i "$DISPLAY" -t 150 -pix_fmt yuv420p "$out/two-clients.mp4" &
recorder=$!

# One profile per window, so the two clients are separate browsers.  Prints
# the id of the new window, which is placed at the given x coordinate.
open_client() {
  local name=$1 x=$2 known=${3:-none} profile window=
  profile=$(mktemp -d)
  firefox --no-remote --profile "$profile" --new-instance \
    "http://127.0.0.1:8000/" > "$out/firefox-$name.log" 2>&1 &
  for _ in $(seq 60); do
    window=$(xdotool search --onlyvisible --class firefox 2>/dev/null \
      | grep -vx "$known" | head -1 || true)
    [ -n "$window" ] && break
    sleep 1
  done
  [ -n "$window" ]
  xdotool windowsize "$window" 950 1060 windowmove "$window" "$x" 0
  echo "$window"
}

left=$(open_client left 0)
right=$(open_client right 960 "$left")

# Wait for both clients to load the game and connect
for _ in $(seq 120); do
  [ "$(grep -c 'connected' "$out/server.log" || true)" -ge 2 ] && break
  sleep 1
done
sleep 10
ffmpeg -loglevel error -f x11grab -video_size 1920x1080 -i "$DISPLAY" \
  -frames:v 1 "$out/connected.png"

# Send keys to one window.  Without a window manager there is no window to
# activate, so focus the window directly and click its canvas, then type
# through XTEST, which reaches the focused window like real key presses.
play() {
  local window=$1
  shift
  xdotool mousemove --window "$window" 475 500 click 1
  xdotool windowfocus --sync "$window"
  for key in "$@"; do
    xdotool key "$key"
    sleep 0.4
  done
}

# Left: move pieces to the left edge and drop them soft
# Right: turn on hard drop, rotate and move pieces right, hold one
for round in 1 2 3; do
  play "$left" Left Left Left Left Down Down Down Down
  play "$right" z Up Right Right Right Down x Down z
  ffmpeg -loglevel error -f x11grab -video_size 1920x1080 -i "$DISPLAY" \
    -frames:v 1 "$out/round-$round.png"
done

sleep 20
ffmpeg -loglevel error -f x11grab -video_size 1920x1080 -i "$DISPLAY" \
  -frames:v 1 "$out/end.png"
kill -INT "$recorder" || true
wait "$recorder" || true

grep 'connected' "$out/server.log"
[ "$(grep -c ') connected' "$out/server.log")" -ge 2 ]
