#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives cinq's Save As and Open panels on Darwin and records what they do.
#   drive.sh APP OUT      APP is cinq.app, OUT the directory for evidence
set -u
app=$1
out=$2
mkdir -p "$out" ~/shows
failures=0
note() { echo "== $*" | tee -a "$out/log.txt"; }
check() {
  local what=$1
  shift
  if "$@"; then
    note "ok: $what"
  else
    note "FAILED: $what"
    failures=$((failures + 1))
  fi
}
shot() {
  screencapture -x "$out/$1.png"
  ./ui list > "$out/$1.txt" 2>&1 || true
}
keystroke() {
  osascript -e "tell application \"System Events\" to keystroke \"$1\"" || true
}
chord() {
  osascript -e "tell application \"System Events\" to keystroke \"$1\" using {$2}" || true
}
press() {
  osascript -e "tell application \"System Events\" to key code $1" || true
}
front() {
  osascript -e 'tell application "System Events" to set frontmost of process "cinq" to true' || true
}
listing() { (cd ~/shows && ls -la) | tee -a "$out/log.txt"; }

# A small show and files that the panels must treat differently
cat > ~/shows/small.cinq.toml <<'TOML'
[[list]]
name = "Main"

[[list.cue]]
id = 1
number = "1"
kind = "memo"
name = "Small show"
TOML
echo plain > ~/shows/notes.txt
cp ~/shows/small.cinq.toml ~/shows/plain.toml
note "before"
listing

open -n -a "$app" --args ~/shows/small.cinq.toml
sleep 12
front
sleep 2
shot 00-start
check "cinq runs" pgrep -x cinq

# Save As with a name without the ending
chord s "control down, shift down"
sleep 3
shot 01-save-panel
keystroke alpha
sleep 1
shot 02-save-typed-alpha
press 36
sleep 3
shot 03-after-alpha
listing
check "alpha.cinq.toml written" test -s ~/shows/alpha.cinq.toml
check "no alpha.toml" test ! -e ~/shows/alpha.toml
check "no alpha.cinq.toml.toml" test ! -e ~/shows/alpha.cinq.toml.toml
check "alpha.cinq.toml holds the show" grep -q "Small show" ~/shows/alpha.cinq.toml
check "title shows alpha.cinq.toml" grep -q "alpha.cinq.toml" "$out/03-after-alpha.txt"

# Save As with the ending typed
chord s "control down, shift down"
sleep 3
shot 04-save-panel-second
keystroke bravo.cinq.toml
sleep 1
shot 05-save-typed-bravo
press 36
sleep 3
shot 06-after-bravo
listing
check "bravo.cinq.toml written" test -s ~/shows/bravo.cinq.toml
check "no bravo.cinq.cinq.toml" test ! -e ~/shows/bravo.cinq.cinq.toml
check "no bravo.cinq.toml.toml" test ! -e ~/shows/bravo.cinq.toml.toml

# Save As with a plain .toml ending, which cinq leaves alone
chord s "control down, shift down"
sleep 3
keystroke delta.toml
sleep 1
shot 07-save-typed-delta
press 36
sleep 3
shot 08-after-delta
listing
check "delta.toml written" test -s ~/shows/delta.toml
check "no delta.toml.cinq.toml" test ! -e ~/shows/delta.toml.cinq.toml

# Open the saved show
chord l "control down"
sleep 3
shot 09-open-panel
./ui click --contains alpha.cinq.toml 10 || note "no alpha.cinq.toml to click in the open panel"
sleep 1
shot 10-open-selected
./ui click Open 5 || press 36
sleep 3
shot 11-after-open
check "title shows alpha.cinq.toml after Open" grep -q "alpha.cinq.toml" "$out/11-after-open.txt"
note "which of the files the open panel listed"
for name in small.cinq.toml alpha.cinq.toml bravo.cinq.toml delta.toml plain.toml notes.txt; do
  grep -c "$name" "$out/09-open-panel.txt" | sed "s|^|$name in open panel: |" | tee -a "$out/log.txt"
done
for name in small.cinq.toml alpha.cinq.toml bravo.cinq.toml delta.toml plain.toml notes.txt; do
  grep -c "$name" "$out/04-save-panel-second.txt" | sed "s|^|$name in save panel: |" | tee -a "$out/log.txt"
done

pkill -x cinq || true
sleep 2

# The saved show opens from the command line too
open -n -a "$app" --args ~/shows/bravo.cinq.toml
sleep 10
front
shot 12-reopen-bravo
check "bravo.cinq.toml opens" grep -q "Small show" "$out/12-reopen-bravo.txt"
pkill -x cinq || true

note "failures: $failures"
exit "$failures"
