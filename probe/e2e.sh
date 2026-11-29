#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives the installed agent through one configuration at a time:
#
#   e2e.sh configure NAME SUMMARY [TOML [ARGUMENT]...]
#   e2e.sh observe NAME EXPECTED
#   e2e.sh apps NAME
#   e2e.sh chrome NAME
#
# Output goes to out/NAME-*.
set -euo pipefail
bin=/usr/local/bin/scrollreversed
plist=~/Library/LaunchAgents/io.yiyuzhou.scrollreversed.plist
config="$HOME/Library/Application Support/scrollreversed/config.toml"
log=/tmp/scrollreversed.log
command=$1 name=$2
shift 2
mkdir -p out

case $command in
configure)
  summary=$1 toml=${2:-}
  shift 2 || shift $#
  launchctl bootout "gui/$(id -u)/io.yiyuzhou.scrollreversed" 2>/dev/null || true
  [[ -f $log ]] && cat "$log" >>out/daemon.log && : >"$log"
  mkdir -p "$(dirname "$config")"
  printf '%b' "$toml" >"$config"
  /usr/libexec/PlistBuddy -c 'Delete :ProgramArguments' -c 'Add :ProgramArguments array' \
    -c "Add :ProgramArguments:0 string $bin" "$plist"
  for argument in "$@"; do
    /usr/libexec/PlistBuddy -c "Add :ProgramArguments: string $argument" "$plist"
  done
  launchctl bootstrap "gui/$(id -u)" "$plist"
  for _ in $(seq 30); do
    if grep -qxF "scrollreversed: version 0.1.0, reversing $summary" "$log"; then
      cat "$log"
      exit 0
    fi
    sleep 1
  done
  cat "$log"
  echo "FAIL: the agent did not start with: $summary"
  exit 1
  ;;
observe)
  expected=$1
  build/observe/observe >"out/$name-observed.txt"
  cat "out/$name-observed.txt"
  diff -u "$expected" "out/$name-observed.txt"
  ;;
apps)
  build/app/app "out/$name-apps.png" | tee "out/$name-apps.txt"
  ;;
chrome)
  chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  [[ -x $chrome ]] || { echo "FAIL: no Google Chrome"; exit 1; }
  python3 -m http.server 8765 --bind 127.0.0.1 --directory probe 2>"out/$name-server.log" &
  server=$!
  "$chrome" --user-data-dir="$(mktemp -d)" --no-first-run --no-default-browser-check \
    --use-mock-keychain --password-store=basic --window-position=0,0 --window-size=800,600 \
    --app=http://127.0.0.1:8765/page.html >"out/$name-chrome-stderr.log" 2>&1 &
  browser=$!
  for _ in $(seq 30); do
    grep -q 'GET /log?loaded' "out/$name-server.log" && break
    sleep 1
  done
  sleep 2
  build/observe/observe post 400 350
  sleep 2
  screencapture -x "out/$name-chrome.png"
  kill "$browser" "$server"
  sed -n 's|.*"GET /log?\([^ ]*\) HTTP.*|\1|p' "out/$name-server.log" |
    python3 -c 'import sys, urllib.parse; [print(urllib.parse.unquote(line.strip())) for line in sys.stdin]' |
    tee "out/$name-chrome.txt"
  grep -q '^wheel' "out/$name-chrome.txt"
  ;;
esac
