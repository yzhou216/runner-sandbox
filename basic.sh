#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Play the milestone-2 game's basic moves with one browser client.
#
# Expects the client in milestone-2/site/, a built server, and an X display of
# 960x1080.  Starts the server with the deterministic bag (S, Z, L, J, T, O,
# I), opens one Firefox window, and sends keys with xdotool on a timeline
# counted from the moment the server logs the connection.  Records the screen
# into out/basic.mp4 and takes screenshots along the way; out/actions.log
# lists every key and screenshot with its time on that timeline.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
size=960x1080
mkdir -p "$out"

# Same configuration as the snapshot's, with the deterministic bag
sed 's/"bag":"RandomSeed"/"bag":"Deterministic"/' \
  "$root/milestone-2/server/config.json" > "$out/config.json"
grep -q '"bag":"Deterministic"' "$out/config.json"

(cd "$root/milestone-2/server" &&
  exec ./../target/debug/server --config "$out/config.json") \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 15 \
  -i "$DISPLAY" -t 240 -pix_fmt yuv420p "$out/basic.mp4" &
recorder=$!

# Profile that prints the page's console to standard output and skips the
# first-run tabs
profile=$(mktemp -d)
cat > "$profile/user.js" << 'EOF'
user_pref("devtools.console.stdout.content", true);
user_pref("datareporting.policy.firstRunURL", "");
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.aboutwelcome.enabled", false);
EOF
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
xdotool windowsize "$window" 960 1080 windowmove "$window" 0 0

# Without a window manager there is no window to activate, so focus the window
# directly and click its canvas; keys then go through XTEST like real presses
focus() {
  xdotool mousemove --window "$window" 480 560 click 1
  xdotool windowfocus --sync "$window"
  xdotool mousemove 955 1075
}

# Wait for the client to connect, which starts its game
for _ in $(seq 1200); do
  grep -q ') connected' "$out/server.log" && break
  sleep 0.1
done
grep ') connected' "$out/server.log"
t0=$(date +%s.%N)
focus

# Seconds since the connection
now() {
  awk -v t0="$t0" -v t="$(date +%s.%N)" 'BEGIN { printf "%.2f", t - t0 }'
}

# Sleep until the given number of seconds after the connection
at() {
  sleep "$(awk -v t0="$t0" -v off="$1" -v t="$(date +%s.%N)" \
    'BEGIN { d = t0 + off - t; printf "%.3f", (d > 0 ? d : 0) }')"
}

key() {
  xdotool key "$1"
  echo "$(now) key $1" >> "$out/actions.log"
}

shot() {
  echo "$(now) shot $1" >> "$out/actions.log"
  ffmpeg -loglevel error -f x11grab -video_size "$size" -i "$DISPLAY" \
    -frames:v 1 "$out/$1.png" &
}

# Piece 1, S: spawn, rotate with Up and with Space, move right into the wall,
# soft drop twice between gravity steps, then lock
at 0.2; shot 00-spawn-s
at 1.0; shot 01-spawn-s
at 2.0; key Up
at 2.6; shot 02-s-rotated-up
at 3.2; key space
at 3.8; shot 03-s-rotated-space
for t in 4.4 4.8 5.2 5.6; do at "$t"; key Right; done
at 6.1; shot 04-s-moved-right
for t in 6.6 7.0 7.4; do at "$t"; key Right; done
at 7.9; shot 05-s-right-wall
at 8.9; shot 06-s-before-down
at 9.2; key Down
at 9.4; shot 07-s-after-down
at 10.8; key Down
at 13.6; shot 08-s-locked-z-spawned

# Piece 2, Z: move left into the wall, soft drop six times, then lock
for t in 14.0 14.4 14.8 15.2 15.6; do at "$t"; key Left; done
at 16.1; shot 09-z-left-wall
for t in 16.4 16.8 17.2 17.6 18.0 18.4; do at "$t"; key Down; done
at 18.8; shot 10-z-soft-dropped
at 25.0; shot 11-z-locked-l-spawned

# Piece 3, L: four rotations, alternating Up and Space, then gravity alone
at 25.4; key Up
at 26.0; shot 12-l-rotated-1
at 26.6; key space
at 27.2; shot 13-l-rotated-2
at 27.8; key Up
at 28.4; shot 14-l-rotated-3
at 29.0; key space
at 29.6; shot 15-l-rotated-4
at 33.0; shot 16-l-falling
at 37.0; shot 17-l-falling
at 38.4; shot 18-l-locked-j-spawned
at 39.2; shot 19-j-falling
at 48.0; shot 20-end

sleep 2
kill -INT "$recorder" || true
wait "$recorder" || true

cat "$out/actions.log"
[ "$(grep -c ') connected' "$out/server.log")" -ge 1 ]
