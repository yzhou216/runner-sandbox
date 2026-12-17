#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Record Chromium on the Mutopia sandbox site with DevTools docked on the
# Network panel, while drive.py rests the pointer on links and clicks them.
#
# Expects an X display of 1920x1080 in DISPLAY and a virtual environment with
# Playwright in venv/.  Writes out/prefetch.mp4, screenshots, the log of the
# actions, and the version and log of Chromium.

set -euxo pipefail

root=$(cd "$(dirname "$0")" && pwd)
out=$root/out
size=1920x1080
mkdir -p "$out"

chromium=$(command -v chromium || command -v chromium-browser ||
  find /usr/local/share/chromium -name chrome -type f -perm -u+x | head -1)
"$chromium" --version | tee "$out/version.txt"

# Profile with DevTools docked at the right on the Network panel, its log
# kept across navigations, and no first-run pages
profile=$(mktemp -d)
mkdir -p "$profile/Default"
touch "$profile/First Run"
cat > "$profile/Default/Preferences" << 'EOF'
{
  "browser": {"has_seen_welcome_page": true},
  "devtools": {
    "preferences": {
      "currentDockState": "\"right\"",
      "panel-selected-tab": "\"network\"",
      "panel-selectedTab": "\"network\"",
      "network-log.preserve-log": "true",
      "InspectorView.splitViewState": "{\"vertical\":{\"size\":900}}"
    },
    "synced_preferences_sync_disabled": {
      "network-log.preserve-log": "true"
    }
  }
}
EOF

ffmpeg -loglevel error -f x11grab -video_size "$size" -framerate 15 \
  -i "$DISPLAY" -pix_fmt yuv420p "$out/prefetch.mp4" &
recorder=$!

"$chromium" --user-data-dir="$profile" --no-first-run \
  --no-default-browser-check --password-store=basic \
  --window-position=0,0 --window-size=1920,1080 \
  --auto-open-devtools-for-tabs --remote-debugging-port=9222 \
  https://runner-sandbox.github.io/MutopiaProject/ > "$out/chromium.log" 2>&1 &
browser=$!
for _ in $(seq 60); do
  curl --silent --fail http://127.0.0.1:9222/json/version > /dev/null && break
  sleep 1
done
sleep 3

status=0
"$root/venv/bin/python3" "$root/drive.py" "$out" || status=$?

kill -INT "$recorder"
wait "$recorder" || true
kill "$browser" || true
exit "$status"
