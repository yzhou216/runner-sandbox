#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# End milestone-2 games with one browser client: first by stacking pieces
# until the next one cannot spawn, then by pressing Escape.
#
# Expects the client in milestone-2/site/, a built server, and an X display.
# Uses the deterministic bag and hard drop, so the stack in the middle columns
# reaches the top after 15 pieces, one line cleared on the way.  Records the
# screen into out/game-over.mp4, takes screenshots at each step, and keeps the
# server log and the browser console, each line prefixed with its Unix time,
# in out/.  Fails unless the client connects three times: at the start, after
# the game over, and after Escape.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
mkdir -p "$out"
size=1280x1024

# Deterministic bag; site/config.json is a symlink to this file
cat > "$root/milestone-2/server/config.json" <<'EOF'
{
    "bag":"Deterministic",
    "animate_title":true,
    "server_addr":"127.0.0.1",
    "server_port":1337,
    "replication_interval_ms":16
}
EOF

(cd "$root/milestone-2/server" && exec ../target/debug/server --config config.json) \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

# Timeline of the script's steps, to match against the logs
mark() {
  echo "$(date -u +%FT%T.%3NZ) $*" | tee -a "$out/timeline.txt"
}

shot() {
  ffmpeg -loglevel error -f x11grab -video_size "$size" -i "$DISPLAY" \
    -frames:v 1 "$out/$1.png"
  mark "screenshot $1.png"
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

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 15 \
  -i "$DISPLAY" -t 400 -pix_fmt yuv420p "$out/game-over.mp4" &
recorder=$!

# Firefox prints the page's console to its stdout with this preference
profile=$(mktemp -d)
echo 'user_pref("devtools.console.stdout.content", true);' > "$profile/user.js"
firefox --no-remote --profile "$profile" --new-instance \
  "http://127.0.0.1:8000/" 2>&1 \
  | while IFS= read -r line; do
    printf '%s %s\n' "$EPOCHREALTIME" "$line"
  done > "$out/firefox.log" &
window=
for _ in $(seq 60); do
  window=$(xdotool search --onlyvisible --class firefox 2>/dev/null | head -1 || true)
  [ -n "$window" ] && break
  sleep 1
done
[ -n "$window" ]
xdotool windowsize "$window" 1280 1024 windowmove "$window" 0 0

wait_connections 1 120
mark "first connection"
sleep 5
shot 01-connected

# Without a window manager there is no window to activate, so focus the
# window directly and click its canvas, then type through XTEST
xdotool mousemove --window "$window" 640 520 click 1
xdotool windowfocus --sync "$window"
sleep 0.5

# Place the first six pieces (S, Z, L, J, T, O) so that the O completes the
# bottom row, which clears one line and raises the score, then hard drop each
# later piece where it spawns until the stack reaches the top.  A piece locks
# 0.8 s after it lands, so a move after a drop slides it along the floor
# before it locks, and the next piece spawns then.  The game is over once the
# server stops hearing from the first client entity or a second one connects.
plans=(
  "Up Right Right Right Right Down"
  "Up Left Left Left Left Down"
  "Right Right Down Right"
  "Left Down Left"
  "Right Right Right Down"
  "Down"
)
key z
over=
for drop in $(seq 24); do
  n=$(printf %02d "$drop")
  shot "02-drop-$n-before"
  # Word splitting turns a plan into its keys
  # shellcheck disable=SC2086
  for k in ${plans[drop - 1]:-Down}; do
    key "$k"
  done
  sleep 1.2
  before=$(heartbeats)
  sleep 1.6
  if [ "$(heartbeats)" -eq "$before" ] || [ "$(connections)" -ge 2 ]; then
    over=$drop
    mark "game over detected after drop $drop"
    break
  fi
done
[ -n "$over" ]

# What the client shows while it is disconnected and after it reconnects
for second in $(seq -w 1 12); do
  shot "03-after-game-over-$second"
  sleep 1
done
wait_connections 2 30 || mark "no reconnection after the game over"
sleep 5
shot 04-new-game

# Show that the new game takes input: move the first piece and soft drop it,
# then turn on hard drop and drop it and the next piece
key Left
key Left
key Down
key Down
sleep 1
shot 05-new-game-moved
key z
key Down
sleep 1.5
key Down
sleep 1.5
shot 05-new-game-before-escape

key Escape
for second in $(seq -w 1 12); do
  shot "06-after-escape-$second"
  sleep 1
done
wait_connections 3 30 || mark "no reconnection after Escape"
sleep 10
shot 07-end

kill -INT "$recorder" || true
wait "$recorder" || true

grep -E 'connected|new client|stale|disconnect|Disconnect' "$out/server.log" \
  | grep -v Heartbeat || true
[ "$(connections)" -ge 3 ]
