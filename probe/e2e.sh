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
  # A page from a local server raised the Local Network prompt for Python,
  # so the page is a file and reports through the console
  "$chrome" --user-data-dir="$(mktemp -d)" --no-first-run --no-default-browser-check \
    --use-mock-keychain --password-store=basic --enable-logging=stderr --v=1 \
    --window-position=0,0 --window-size=800,600 \
    --app="file://$PWD/probe/page.html" >"out/$name-chrome-stderr.log" 2>&1 &
  browser=$!
  for _ in $(seq 30); do
    grep -q 'probe: loaded' "out/$name-chrome-stderr.log" && break
    sleep 1
  done
  sleep 2
  build/observe/observe post 400 350
  sleep 3
  screencapture -x "out/$name-chrome.png"
  # Window title, which the page also writes to, as evidence besides the console
  osascript -e 'tell application "System Events" to get name of every window of process "Google Chrome"' \
    >"out/$name-chrome-title.txt" 2>&1 || true
  kill "$browser"
  wait "$browser" || true
  sed -n 's|.*"probe: \(.*\)", source:.*|\1|p' "out/$name-chrome-stderr.log" | tee "out/$name-chrome.txt"
  grep -q '^wheel' "out/$name-chrome.txt"
  ;;
esac
