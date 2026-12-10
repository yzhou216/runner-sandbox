#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Show the hard drop toggle of the milestone-2 game with one browser client.
#
# Expects the client in milestone-2/site/, a built server, and an X display.
# Uses the deterministic bag (S, Z, L, ...), records the screen into
# out/hard-drop.mp4, and takes a screenshot before and after each key.  Every
# key press is logged in out/keys.log with its time since the recording
# started, and the filled cells of every screenshot in out/cells.log.  Fails
# unless the server logs a connected client.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
mkdir -p "$out"
size=1024x1080

# The client fetches site/config.json, a symlink to server/config.json
cat > "$root/milestone-2/server/config.json" << 'EOF'
{
    "bag":"Deterministic",
    "animate_title":true,
    "server_addr":"127.0.0.1",
    "server_port":1337,
    "replication_interval_ms":16
}
EOF

(cd "$root/milestone-2/server" &&
  exec ./../target/debug/server --config config.json) \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

profile=$(mktemp -d)
printf '%s\n' 'user_pref("datareporting.policy.firstRunURL", "");' \
  'user_pref("browser.aboutwelcome.enabled", false);' > "$profile/user.js"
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
xdotool windowsize "$window" 1024 1080 windowmove "$window" 0 0

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 30 \
  -i "$DISPLAY" -t 180 -pix_fmt yuv420p "$out/hard-drop.mp4" &
recorder=$!
start=$(date +%s.%N)

# Grab one raw frame into out/raw/<name>.rgb, which is fast enough to poll
grab() {
  ffmpeg -loglevel error -y -f x11grab -video_size "$size" -i "$DISPLAY" \
    -frames:v 1 -f rawvideo -pix_fmt rgb24 "$out/raw/$1.rgb"
}

# Save a raw frame as out/<name>.png and log the filled cells it shows
save() {
  ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -video_size "$size" \
    -i "$out/raw/$1.rgb" "$out/$1.png"
  echo "$1: $(python3 -I "$root/cells.py" "$out/raw/$1.rgb")" \
    >> "$out/cells.log"
}

shot() {
  grab "$1"
  save "$1"
}

# Without a window manager there is no window to activate, so focus the
# window directly and click its canvas, then type through XTEST.  The pointer
# then moves off the board, where it hides no tile label.
focus() {
  xdotool mousemove --window "$window" 512 560 click 1
  xdotool windowfocus --sync "$window"
  xdotool mousemove --window "$window" 1010 1070
}

press() {
  xdotool key "$1"
  awk -v now="$(date +%s.%N)" -v start="$start" -v key="$1" \
    'BEGIN { printf "%.3f %s\n", now - start, key }' >> "$out/keys.log"
}

# Press Down right after gravity moves the piece, with screenshots before and
# after, so that both fall within one gravity interval of 0.8 s
soft_down() {
  local before after
  grab poll
  before=$(python3 -I "$root/cells.py" "$out/raw/poll.rgb")
  for _ in $(seq 40); do
    grab poll
    after=$(python3 -I "$root/cells.py" "$out/raw/poll.rgb")
    [ "$after" != "$before" ] && break
  done
  [ "$after" != "$before" ]
  mv "$out/raw/poll.rgb" "$out/raw/$1.rgb"
  press Down
  sleep 0.1
  grab "$2"
  save "$1"
  save "$2"
}

mkdir -p "$out/raw"

# Wait for the client to load the game and connect
for _ in $(seq 180); do
  grep -q ') connected' "$out/server.log" && break
  sleep 1
done
grep ') connected' "$out/server.log"
sleep 4
focus
sleep 0.5

# Hard drop off: Down moves the S piece one row
shot 01-off
soft_down 02-off-before-down 03-off-soft-down
sleep 0.5

# Hard drop on: Down lands the S piece on the floor
press z
sleep 0.5
shot 04-on
press Down
sleep 0.3
shot 05-on-hard-drop-s
sleep 1.5

# The Z piece spawns and lands on the S piece
shot 06-z-spawned
press Down
sleep 0.3
shot 07-on-hard-drop-z
sleep 1.5

# Hard drop off again: Down moves the L piece one row
press z
sleep 0.5
shot 08-off-again
soft_down 09-off-before-down 10-off-soft-down
sleep 3
shot 11-end

kill -INT "$recorder" || true
wait "$recorder" || true
rm -r "$out/raw"
cat "$out/keys.log" "$out/cells.log"
