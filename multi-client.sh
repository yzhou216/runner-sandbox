#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Play the milestone-2 game with three browser clients against one server,
# take one of the browsers away, and keep playing with the other two.
#
# Adapted from demo.sh on branch milestone-2/2026-12-10-server.  Expects the
# client in milestone-2/site/, a built server, and an X display of 2880x1080.
# Opens three Firefox windows side by side, each with its own profile, sends
# each its own keys with xdotool, sends the middle browser the signal named
# by SIGNAL (KILL by default, or STOP to freeze it with its socket left open),
# and records the screen into out/multi-client.mp4, with screenshots along
# the way.  Fails unless the server logs three connected clients and then
# drops the middle one while keeping the other two.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
profiles=$(mktemp -d)
size=2880x1080
signal=${SIGNAL:-KILL}
mkdir -p "$out"

# Log an event with a timestamp in the server log's format
event() {
  echo "$(date -u +%Y-%m-%dT%H:%M:%S.%6NZ) $*" | tee -a "$out/events.log" >&2
}

shot() {
  ffmpeg -loglevel error -f x11grab -video_size "$size" -i "$DISPLAY" \
    -frames:v 1 "$out/$1.png"
  event "screenshot $1.png"
}

# Number of links in the server's latest periodic state line
links() {
  sed -n 's/.*Server { links: \[\(.*\)\] }.*/\1/p' "$out/server.log" \
    | tail -1 | tr ',' '\n' | grep -c v || true
}

(cd "$root/milestone-2/server" &&
  NO_COLOR=1 RUST_LOG=info,lightyear_replication::control=trace \
    exec ./../target/debug/server --config config.json) \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 10 \
  -i "$DISPLAY" -t 300 -c:v libx264 -preset veryfast -crf 26 \
  -pix_fmt yuv420p "$out/multi-client.mp4" &
recorder=$!

# One profile per window, so the clients are separate browsers.  Prints the
# id of the new window, which is placed at the given x coordinate.  The third
# argument lists the windows already open, one per line.
open_client() {
  local name=$1 x=$2 known=${3:-none} profile=$profiles/$1 window=
  mkdir -p "$profile"
  printf 'user_pref("%s", %s);\n' \
    datareporting.policy.dataSubmissionPolicyBypassNotification true \
    browser.aboutwelcome.enabled false \
    > "$profile/user.js"
  firefox --no-remote --profile "$profile" --new-instance \
    "http://127.0.0.1:8000/" > "$out/firefox-$name.log" 2>&1 &
  for _ in $(seq 60); do
    window=$(xdotool search --onlyvisible --class firefox 2>/dev/null \
      | grep -vxF "$known" | head -1 || true)
    [ -n "$window" ] && break
    sleep 1
  done
  [ -n "$window" ]
  xdotool windowsize "$window" 950 1060 windowmove "$window" "$x" 0
  event "window $window is the $name client"
  echo "$window"
}

left=$(open_client left 0)
middle=$(open_client middle 960 "$left")
right=$(open_client right 1920 "$left"$'\n'"$middle")

# Wait for the three clients to load the game and connect
for _ in $(seq 180); do
  [ "$(grep -c ') connected' "$out/server.log" || true)" -ge 3 ] && break
  sleep 1
done
event "server logged $(grep -c ') connected' "$out/server.log" || true) connections"

# Map each browser's sockets to the game server to its window, so the
# server's client ids, which log the remote port, can be told apart.  A
# socket may belong to a child process, so walk up to the process started
# with the profile.
browser_of() {
  local pid=$1
  while [ "${pid:-0}" -gt 1 ]; do
    tr '\0' ' ' < "/proc/$pid/cmdline" | grep -o "$profiles/[a-z]*" \
      | head -1 | xargs -r basename && return
    pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
  done
  echo unknown
}
connections() {
  ss -Htnp state established '( dport = :1337 )' |
    while read -r _ _ local _ process; do
      pid=$(echo "$process" | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2)
      echo "port ${local##*:} pid $pid browser $(browser_of "$pid")"
    done
}
connections | tee "$out/connections.txt" || true

sleep 8
shot 1-connected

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

# Left: move pieces to the left and drop them soft, one row per key
# Middle: turn on hard drop once, then rotate, move, and drop pieces at once
# Right: keep hard drop off, hold pieces and swap them back
left_keys=("Left Left Left Left Down Down Down" "Left Down Down Down Down"
  "Left Left Left Down Down Down" "Left Left Down Down Down Down"
  "Left Left Left Left Down Down" "Left Down Down Down")
middle_keys=("z Up Right Right Right Down" "Left Left Left Left Down"
  "Up Up Down" "Right Right Down" "Left Left Down")
right_keys=("x Right Right Right Down Down" "Up Right Down Down Down"
  "x Left Left Down Down" "Right Right Right Right Down Down"
  "x Up Left Down Down" "Right Down Down")

for round in 0 1 2; do
  # Word splitting turns each round's string into one key per argument
  # shellcheck disable=SC2086
  play "$left" ${left_keys[$round]}
  # shellcheck disable=SC2086
  play "$middle" ${middle_keys[$round]}
  # shellcheck disable=SC2086
  play "$right" ${right_keys[$round]}
  shot "2-round-$((round + 1))"
done

# Signal the middle browser with all its processes
tree() {
  local pid
  for pid in "$@"; do
    echo "$pid"
    # shellcheck disable=SC2046
    tree $(pgrep -P "$pid" || true)
  done
}
# shellcheck disable=SC2046
victims=$(tree $(pgrep -f "$profiles/middle") | sort -u | xargs)
shot 3-before-kill
event "links before the kill: $(links)"
event "sending SIG$signal to the middle browser: pids $victims"
# shellcheck disable=SC2086
kill "-$signal" $victims
sleep 1
event "middle browser processes left: $(pgrep -f "$profiles/middle" | xargs)"
shot "4-sig${signal,,}"

# The other two play on while the server notices
dropped=no
for _ in $(seq 30); do
  if [ "$(links)" -eq 2 ]; then
    dropped=yes
    break
  fi
  sleep 1
done
event "links after the kill: $(links), dropped: $dropped"
connections | tee "$out/connections-after-kill.txt" || true
shot 5-dropped

for round in 3 4 5; do
  # shellcheck disable=SC2086
  play "$left" ${left_keys[$round]}
  # shellcheck disable=SC2086
  play "$right" ${right_keys[$round]}
  shot "6-after-kill-round-$((round + 1))"
done

sleep 10
shot 7-end
# shellcheck disable=SC2086
[ "$signal" = KILL ] || kill -KILL $victims
kill -INT "$recorder" || true
wait "$recorder" || true

# Keep the lines that matter: connections, disconnections, despawns, link
# changes, and owned entity counts
grep -E 'connected|stale|disconnect|Disconnect|Despawn|despawned|new client|owned entities|ERROR|WARN|panicked' \
  "$out/server.log" > "$out/server-summary.log" || true
sed -n 's/^\([^ ]*\) .*Server { links: \(.*\) }.*/\1 links \2/p' \
  "$out/server.log" | uniq -f1 > "$out/server-links.log" || true

grep ') connected' "$out/server.log"
[ "$(grep -c ') connected' "$out/server.log")" -ge 3 ]
[ "$dropped" = yes ]
