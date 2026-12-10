#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Clear lines in the milestone-2 game with one browser client.
#
# Expects the client in milestone-2/site/, a built server, and an X display.
# Starts the server with the deterministic bag, opens one Firefox window, turns
# hard drop on, and places each piece with the keys in lines-score.plan.  Each
# line of the plan names the piece, its keys, and the number of lines that
# piece clears, if any.  Before and after each clearing piece lands, the
# script takes a screenshot; the whole session is recorded into
# out/lines-score.mp4.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
mkdir -p "$out"

# Deterministic bag; the client reads the same file through site/config.json
config=$root/milestone-2/server/config.json
sed -i 's/"bag":"RandomSeed"/"bag":"Deterministic"/' "$config"
cat "$config"
grep -q '"Deterministic"' "$config"

(cd "$root/milestone-2/server" && exec ./../target/debug/server --config config.json) \
  > "$out/server.log" 2>&1 &
(cd "$root/milestone-2/site" && exec python3 -m http.server 8000) \
  > "$out/http.log" 2>&1 &
sleep 3

shot() {
  ffmpeg -nostdin -loglevel error -f x11grab -video_size 1280x1024 -i "$DISPLAY" \
    -frames:v 1 "$out/$1.png"
}

ffmpeg -nostdin -loglevel error -f x11grab -video_size 1280x1024 -framerate 15 \
  -i "$DISPLAY" -t 400 -pix_fmt yuv420p "$out/lines-score.mp4" &
recorder=$!

profile=$(mktemp -d)
firefox --no-remote --profile "$profile" --new-instance \
  "http://127.0.0.1:8000/" > "$out/firefox.log" 2>&1 &
window=
for _ in $(seq 60); do
  window=$(xdotool search --onlyvisible --class firefox 2>/dev/null | head -1 || true)
  [ -n "$window" ] && break
  sleep 1
done
[ -n "$window" ]
xdotool windowsize "$window" 1280 1024 windowmove "$window" 0 0

# Wait for the client to connect.  The first piece spawns then and starts to
# fall, so the keys must start before it lands.
for _ in $(seq 120); do
  grep -q ') connected' "$out/server.log" && break
  sleep 1
done
grep ') connected' "$out/server.log"
sleep 4

# Without a window manager there is no window to activate, so focus the window
# directly and click its canvas, then type through XTEST
xdotool mousemove --window "$window" 640 500 click 1
xdotool windowfocus --sync "$window"
sleep 0.5
xdotool key z
sleep 0.5
shot 00-start

n=0
# Read the plan from its own descriptor, so that no command in the loop eats it
while read -r piece clears keys <&3; do
  case $piece in '' | '#'*) continue ;; esac
  n=$((n + 1))
  name=$(printf '%02d-%s' "$n" "$piece")
  for key in $keys; do
    if [ "$key" = Down ] && [ "$clears" != 0 ]; then
      shot "$name-before-clear-$clears"
    fi
    xdotool key "$key"
    sleep 0.4
  done
  # Lockdown takes 0.8 s, then the lines go and the next piece spawns
  sleep 1
  if [ "$clears" != 0 ]; then
    shot "$name-after-clear-$clears"
  fi
done 3< "$root/lines-score.plan"

sleep 3
shot zz-end
kill -INT "$recorder" || true
wait "$recorder" || true
