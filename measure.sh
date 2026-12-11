#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Play a scripted session of the milestone-2 game with one Firefox client,
# measure the client, and take screenshots of what it draws:
#
#   measure.sh SNAPSHOT OUT
#
# Expects the instrumented client in SNAPSHOT/site/, the server in
# $CARGO_TARGET_DIR/debug/server, and a 1024x1080 X display.  Uses the
# deterministic bag (S, Z, L, J, T, O, I, ...) and hard drop.
#
# - Game 1 places the first six pieces so that the O clears the bottom row,
#   drops six more where they spawn, and ends with Escape.
# - Game 2 moves the first piece with hard drop off, places the first six
#   pieces as in game 1, holds the I, swaps it back, and drops every later
#   piece where it spawns until the game is over.
# - Game 3 moves its first piece and ends with Escape; game 4 is only shown.
#
# Writes to the directory OUT: the browser console with the PROBE lines
# (firefox.log), the CPU time of the Firefox processes every 5 s (cpu.log),
# server.log, timeline.txt with the session's start and end and the CPU time
# at both, screenshots in shots/ with the cells each shows in cells.log, and
# session.mp4.  Stops the programs it started when it is done.  Fails unless
# the client connects four times.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
snapshot=$(cd "$1" && pwd)
out=$(mkdir -p "$2" && cd "$2" && pwd)
mkdir -p "$out/raw" "$out/shots"
size=1024x1080

# The client fetches site/config.json, a symlink to server/config.json
cat > "$snapshot/server/config.json" << 'EOF'
{
    "bag":"Deterministic",
    "animate_title":true,
    "server_addr":"127.0.0.1",
    "server_port":1337,
    "replication_interval_ms":16
}
EOF

(cd "$snapshot/server" &&
  exec "$CARGO_TARGET_DIR/debug/server" --config config.json) \
  > "$out/server.log" 2>&1 &
server=$!
(cd "$snapshot/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
http=$!
sleep 3

# Steps of the script with their Unix time, to match against the logs
mark() {
  printf '%s %s %s\n' "$EPOCHREALTIME" "$(date -u +%T.%3N)" "$*" \
    | tee -a "$out/timeline.txt"
}

shot() {
  ffmpeg -loglevel error -y -f x11grab -video_size "$size" -i "$DISPLAY" \
    -frames:v 1 -f rawvideo -pix_fmt rgb24 "$out/raw/$1.rgb"
  mark "screenshot $1"
  ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -video_size "$size" \
    -i "$out/raw/$1.rgb" "$out/shots/$1.png"
  echo "$1 $(python3 "$root/cells.py" "$out/raw/$1.rgb")" >> "$out/cells.log"
  rm "$out/raw/$1.rgb"
}

connections() {
  grep -c ') connected' "$out/server.log" || true
}

heartbeats() {
  grep -c 'Heartbeat received' "$out/server.log" || true
}

# Wait up to the given number of seconds for the given number of connections
wait_connections() {
  local count=$1 seconds=$2
  for _ in $(seq "$seconds"); do
    [ "$(connections)" -ge "$count" ] && return 0
    sleep 1
  done
  return 1
}

key() {
  xdotool key "$1"
  mark "key $1"
  sleep 0.4
}

cpu() {
  mark "cpu $1 $(python3 "$root/cpu.py" "$firefox")"
}

# Firefox prints the page's console to its stdout with the first preference;
# the second and third give performance.now() its full resolution
profile=$(mktemp -d)
cat > "$profile/user.js" << 'EOF'
user_pref("devtools.console.stdout.content", true);
user_pref("privacy.reduceTimerPrecision", false);
user_pref("privacy.reduceTimerPrecision.unconditional", false);
user_pref("datareporting.policy.firstRunURL", "");
user_pref("browser.aboutwelcome.enabled", false);
EOF
firefox --no-remote --profile "$profile" --new-instance \
  "http://127.0.0.1:8000/" \
  > >(set +x
    while IFS= read -r line; do
      printf '%s %s\n' "$EPOCHREALTIME" "$line"
    done > "$out/firefox.log") 2>&1 &
firefox=$!
window=
for _ in $(seq 60); do
  window=$(xdotool search --onlyvisible --class firefox 2>/dev/null \
    | head -1 || true)
  [ -n "$window" ] && break
  sleep 1
done
[ -n "$window" ]
xdotool windowsize "$window" 1024 1080 windowmove "$window" 0 0

(set +x
  while :; do
    echo "$EPOCHREALTIME $(python3 "$root/cpu.py" "$firefox")"
    sleep 5
  done) > "$out/cpu.log" 2>&1 &
sampler=$!

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 10 \
  -i "$DISPLAY" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -t 600 \
  "$out/session.mp4" &
recorder=$!

wait_connections 1 180
mark "first connection"
sleep 8
shot 00-connected

# Without a window manager there is no window to activate, so focus the
# window directly and click its canvas, then type through XTEST.  The pointer
# then moves off the board, where it hides no tile.
xdotool mousemove --window "$window" 512 560 click 1
xdotool windowfocus --sync "$window"
xdotool mousemove --window "$window" 1010 1070
sleep 0.5

# Keys for the first pieces of a game: the first six clear the bottom row.
# A piece locks 0.8 s after it lands, so a move after a drop slides it along
# the floor before it locks.
plans=(
  "Up Right Right Right Right Down"
  "Up Left Left Left Left Down"
  "Right Right Down Right"
  "Left Down Left"
  "Right Right Right Down"
  "Down"
)

# Play a game with a screenshot before each piece: the given plans first,
# then a drop for every later piece, until the game is over.  The game is
# over once the server stops hearing from the client or it connects again.
play() {
  local game=$1 drop n before connected
  shift
  local keys=("$@")
  connected=$(connections)
  for drop in $(seq 30); do
    n=$(printf %02d "$drop")
    shot "$game-piece-$n"
    # Word splitting turns a plan into its keys
    # shellcheck disable=SC2086
    for k in ${keys[drop - 1]:-Down}; do
      key "$k"
    done
    sleep 1.2
    before=$(heartbeats)
    sleep 1.6
    if [ "$(heartbeats)" -eq "$before" ] ||
      [ "$(connections)" -gt "$connected" ]; then
      mark "$game over after piece $drop"
      return 0
    fi
  done
  return 1
}

# What the client shows while it is disconnected, and the next game, whose
# first piece spawns right after the client connects
after_game() {
  local game=$1 count=$2 i
  for i in 1 2 3 4 5 6; do
    shot "$game-after-$i"
    sleep 0.3
  done
  wait_connections "$count" 30
  mark "connection $count"
  sleep 1.5
}

mark "session start"
cpu start

key z
for drop in $(seq 12); do
  n=$(printf %02d "$drop")
  shot "g1-piece-$n"
  # shellcheck disable=SC2086
  for k in ${plans[drop - 1]:-Down}; do
    key "$k"
  done
  sleep 2.8
done
shot g1-before-escape
key Escape
after_game g1 2

shot g2-piece-01-spawned
key Left
key Left
shot g2-piece-01-left
key Right
key Right
key Down
key Down
shot g2-piece-01-down
key z
play g2 "${plans[@]}" x x
after_game g2 3

shot g3-piece-01-spawned
key Left
key Down
key Down
shot g3-piece-01-moved
key Escape
after_game g3 4
shot g4-start

cpu end
mark "session end"
sleep 3

kill "$sampler" || true
kill -INT "$recorder" || true
wait "$recorder" || true
kill "$firefox" "$server" "$http" || true
sleep 3
rmdir "$out/raw"

grep -E 'connected|stale|disconnect|Disconnect' "$out/server.log" \
  | grep -v Heartbeat || true
[ "$(connections)" -ge 4 ]
