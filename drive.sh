#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives cinq's Save As and Open panels on Darwin and records what they do.
# Every case starts cinq afresh on a small show.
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
keystroke() { osascript -e "tell application \"System Events\" to keystroke \"$1\"" || true; }
chord() { osascript -e "tell application \"System Events\" to keystroke \"$1\" using {$2}" || true; }
press() { osascript -e "tell application \"System Events\" to key code $1" || true; }
front() { osascript -e 'tell application "System Events" to set frontmost of process "cinq" to true' || true; }
listing() { (cd ~/shows && ls) | tr '\n' ' ' | sed 's|^|files: |' | tee -a "$out/log.txt"; echo | tee -a "$out/log.txt"; }

start() {
  pkill -x cinq || true
  sleep 2
  open -n -a "$app" --args ~/shows/"$1"
  sleep 10
  front
  sleep 2
}

cat > ~/shows/small.cinq.toml <<'TOML'
[[list]]
name = "Main"

[[list.cue]]
id = 1
number = "1"
kind = "memo"
name = "Small show"
TOML
sed 's/Small show/Other show/' ~/shows/small.cinq.toml > ~/shows/other.cinq.toml
echo plain > ~/shows/notes.txt
cp ~/shows/small.cinq.toml ~/shows/plain.toml
note "before"
listing

# Save As, typing NAME unless it is -, and pressing Return on any dialog
# that macOS raises
saveas() {
  local case=$1 typed=$2
  note "case $case: typed ${typed}"
  start small.cinq.toml
  chord s "control down, shift down"
  sleep 3
  shot "$case-1-panel"
  [ "$typed" = - ] || keystroke "$typed"
  sleep 1
  shot "$case-2-typed"
  press 36
  sleep 3
  shot "$case-3-after-return"
  if grep -q "required" "$out/$case-3-after-return.txt"; then
    note "case $case: macOS raised a dialog"
    press 36
    sleep 3
    shot "$case-4-after-dialog"
  fi
  listing
  note "case $case: title $(grep -o '[^ |]* - cinq' "$out/$case-"[34]-*.txt | tail -1)"
}
saveas bare alpha
check "bare: alpha.cinq.toml written" test -s ~/shows/alpha.cinq.toml
check "bare: no alpha.toml, alpha.cfg, or alpha.cfg.cinq.toml" \
  test ! -e ~/shows/alpha.toml -a ! -e ~/shows/alpha.cfg -a ! -e ~/shows/alpha.cfg.cinq.toml
saveas ending bravo.cinq.toml
check "ending: bravo.cinq.toml written" test -s ~/shows/bravo.cinq.toml
check "ending: no bravo.cinq.toml.toml" test ! -e ~/shows/bravo.cinq.toml.toml
saveas toml charlie.toml
check "toml: charlie.cinq.toml written" test -s ~/shows/charlie.cinq.toml
check "toml: no charlie.toml or charlie.toml.toml" test ! -e ~/shows/charlie.toml -a ! -e ~/shows/charlie.toml.toml
saveas kept -
note "kept: small.cinq.toml still holds the show"
check "kept: small.cinq.toml holds the show" grep -q "Small show" ~/shows/small.cinq.toml

# Open, choosing a show that the panel lists
note "case open"
start small.cinq.toml
chord l "control down"
sleep 3
shot open-1-panel
sleep 5
shot open-2-panel-later
./ui click --contains other.cinq.toml 10 || note "no other.cinq.toml to click in the open panel"
sleep 1
shot open-3-clicked
./ui click Open 5 || press 36
sleep 3
shot open-4-after
if ! grep -q "other.cinq.toml - cinq" "$out/open-4-after.txt"; then
  note "open: the click did not open it, trying Go to the Folder"
  press 53
  sleep 2
  chord l "control down"
  sleep 3
  chord g "command down, shift down"
  sleep 2
  keystroke "$HOME/shows/other.cinq.toml"
  press 36
  sleep 2
  shot open-5-go-to
  press 36
  sleep 3
  shot open-6-after-go-to
fi
check "open: other.cinq.toml opened" grep -q "other.cinq.toml - cinq" "$out"/open-[46]-after*.txt
for name in small.cinq.toml other.cinq.toml alpha.cinq.toml bravo.cinq.toml charlie.cinq.toml plain.toml notes.txt; do
  note "open panel text lists $name: $(grep -c "$name" "$out/open-2-panel-later.txt")"
done

# Saved shows open from the command line
for name in alpha.cinq.toml bravo.cinq.toml; do
  start "$name"
  shot "reopen-$name"
  check "$name opens" grep -q "$name - cinq" "$out/reopen-$name.txt"
done
pkill -x cinq || true
note "failures: $failures"
exit "$failures"
