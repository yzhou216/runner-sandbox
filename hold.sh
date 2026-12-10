#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Show the hold feature of the milestone-2 game with one browser client.
#
# Expects the client in milestone-2/site/, a built server, and an X display.
# Starts the server with the deterministic bag (S, Z, L, J, T, O, I), opens
# one Firefox window, sends keys with xdotool, and records the screen into
# out/hold.mp4, with screenshots of each step in out/NN-*.png.  The steps are
# logged with their time since the start of the recording in out/steps.log.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
mkdir -p "$out/xwd"

# Deterministic bag, the rest as in the snapshot's configuration
sed 's/"bag":"RandomSeed"/"bag":"Deterministic"/' \
  "$root/milestone-2/server/config.json" > "$out/config.json"
grep -q '"Deterministic"' "$out/config.json"

(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 1

ffmpeg -loglevel error -f x11grab -video_size 960x1080 -framerate 15 \
  -i "$DISPLAY" -t 120 -pix_fmt yuv420p "$out/hold.mp4" &
recorder=$!
start=$(date +%s.%N)

# Start the server only now, so that the first piece starts falling as late
# as possible
(cd "$root/milestone-2/server" && exec ./../target/debug/server \
  --config "$out/config.json") > "$out/server.log" 2>&1 &
sleep 2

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
xdotool windowsize "$window" 950 1060 windowmove "$window" 0 0

# Take a screenshot fast with xwd; converted to PNG at the end
shot() {
  xwd -root -silent > "$out/xwd/$1.xwd"
  printf '%6.2f %s\n' "$(echo "$(date +%s.%N) - $start" | bc)" "$1" \
    >> "$out/steps.log"
}

# Press one key in the focused window and log it
press() {
  xdotool key "$1"
  printf '%6.2f key %s\n' "$(echo "$(date +%s.%N) - $start" | bc)" "$1" \
    >> "$out/steps.log"
}

for _ in $(seq 120); do
  grep -q ') connected' "$out/server.log" && break
  sleep 0.5
done
grep ') connected' "$out/server.log"
sleep 3

# Without a window manager there is no window to activate, so focus the
# window directly and click its canvas, then type through XTEST
xdotool mousemove --window "$window" 475 500 click 1
xdotool windowfocus --sync "$window"
sleep 0.5

# Active S, Next Z, Hold empty
shot 01-before-hold
# S goes to Hold, Z becomes active, Next shows L
press x
sleep 0.6
shot 02-after-first-hold
# Rotate Z
press Up
sleep 0.6
shot 03-rotated
# Swap: S active again, Hold shows the rotated Z, Next still L
press x
sleep 0.6
shot 04-after-swap-back

# Hard drop S onto the floor and let it lock; L spawns, Next shows J
press z
sleep 0.4
press Down
sleep 2.5
shot 05-s-locked
# Hard drop L onto S, then swap it with the rotated Z before L locks.  Z
# placed by its center cell would overlap S, so it is kicked up one row.
press Down
sleep 0.2
shot 06-l-landed
press x
sleep 0.3
shot 07-after-kick
sleep 2.5
shot 08-end

sleep 2
kill -INT "$recorder" || true
wait "$recorder" || true

for f in "$out"/xwd/*.xwd; do
  ffmpeg -loglevel error -i "$f" "$out/$(basename "$f" .xwd).png"
done
rm -r "$out/xwd"
cat "$out/steps.log"
