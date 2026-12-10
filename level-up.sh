#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Play the milestone-2 game in one browser client until it levels up.
#
# Expects the client in milestone-2/site/, a built server, and an X display.
# Starts the server with the deterministic bag (S, Z, L, J, T, O, I), turns on
# hard drop, and places 28 planned pieces: the 26th clears the 10th line,
# which moves the game to level 1, and the 28th clears a line at level 1.
# The 6th piece (level 0) and the 27th piece (level 1), both O pieces that
# fall 18 rows, fall by gravity alone, so the video shows both drop speeds.
# Records the screen into out/level-up.mp4 and takes a screenshot after each
# piece.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
mkdir -p "$out/pieces"
size=1280x1024

sed 's/"bag": *"[A-Za-z]*"/"bag":"Deterministic"/' \
  "$root/milestone-2/server/config.json" > "$out/config.json"
grep -q '"bag":"Deterministic"' "$out/config.json"

(cd "$root/milestone-2/server" &&
  exec ./../target/debug/server --config "$out/config.json") \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 15 \
  -i "$DISPLAY" -t 400 -pix_fmt yuv420p "$out/level-up.mp4" &
recorder=$!
start=$EPOCHREALTIME

# Log an event with the seconds since the recording started
mark() {
  awk -v now="$EPOCHREALTIME" -v start="$start" -v what="$*" \
    'BEGIN { printf "%7.2f %s\n", now - start, what }' >> "$out/timeline.log"
}

# Take a screenshot in the background, so that the keys keep their timing
shot() {
  ffmpeg -loglevel error -f x11grab -video_size "$size" -i "$DISPLAY" \
    -frames:v 1 "$out/$1.png" &
  mark "screenshot $1"
}

profile=$(mktemp -d)
firefox --no-remote --profile "$profile" --new-instance \
  "http://127.0.0.1:8000/" > "$out/firefox.log" 2>&1 &
window=
for _ in $(seq 60); do
  window=$(xdotool search --onlyvisible --class firefox 2>/dev/null \
    | head -1 || true)
  [ -n "$window" ] && break
  sleep 1
done
[ -n "$window" ]
xdotool windowsize "$window" 1280 1024 windowmove "$window" 0 0

# The first piece spawns when the client connects and falls 18 rows in 14.4 s
for _ in $(seq 120); do
  grep -q ') connected' "$out/server.log" && break
  sleep 0.5
done
grep ') connected' "$out/server.log"
mark connected
sleep 3
shot 00-start

# Without a window manager there is no window to activate, so focus the
# window directly and click its canvas, then type through XTEST
xdotool mousemove --window "$window" 640 512 click 1
xdotool windowfocus --sync "$window"
sleep 0.3

keys() {
  for key in "$@"; do
    xdotool key "$key"
    sleep 0.3
  done
}

keys z
mark "hard drop on"

# One line per piece: the keys sent right after it spawns.  Lines without
# Down let the piece fall by gravity.
plan=(
  "Right Right Right Right Down"     #  1 S
  "Up Right Right Right Down"        #  2 Z
  "Up Up Up Right Right Down"        #  3 L
  "Up Left Left Down"                #  4 J
  "Up Up Down"                       #  5 T
  "Left Left Left Left"              #  6 O, gravity, 1 line, score 40
  "Up Right Right Right Right Down"  #  7 I, 1 line, score 80
  "Right Down"                       #  8 S
  "Up Left Down"                     #  9 Z
  "Up Up Right Right Down"           # 10 L
  "Up Up Left Left Left Down"        # 11 J, 1 line, score 120
  "Up Up Left Left Left Down"        # 12 T, 1 line, score 160
  "Left Left Left Left Down"         # 13 O
  "Right Down"                       # 14 I
  "Up Left Left Down"                # 15 S
  "Up Right Right Right Right Down"  # 16 Z, 2 lines, score 260
  "Right Right Right Down"           # 17 L
  "Down"                             # 18 J, 1 line, score 300
  "Left Left Left Down"              # 19 T
  "Right Right Right Down"           # 20 O
  "Up Right Right Right Right Down"  # 21 I
  "Down"                             # 22 S, 1 line, score 340
  "Left Left Down"                   # 23 Z
  "Up Left Left Left Left Down"      # 24 L
  "Up Up Right Right Right Down"     # 25 J, 1 line, score 380
  "Down"                             # 26 T, 1 line (10th), score 420, level 1
  "Left Left"                        # 27 O, gravity at level 1
  "Right Right Down"                 # 28 I, 1 line, score 420 + 80 = 500
)

for i in "${!plan[@]}"; do
  n=$(printf '%02d' $((i + 1)))
  mark "piece $n: ${plan[$i]}"
  # shellcheck disable=SC2086
  keys ${plan[$i]}
  case ${plan[$i]} in
    *Down) sleep 1.5 ;;
    # 18 rows at 0.8 s (level 0) or 0.717 s (level 1), then the lockdown
    *) sleep 17 ;;
  esac
  shot "pieces/piece-$n"
  case $n in
    25) shot 01-before-level-up ;;
    26) shot 02-level-up ;;
    27) shot 03-before-level-1-clear ;;
    28) shot 04-level-1-clear ;;
  esac
done

sleep 3
shot 05-end
mark end
sleep 1
kill -INT "$recorder" || true
wait "$recorder" || true
cat "$out/timeline.log"
