#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives yabai, skhd, and the desktops of the runner:
#
#   test.sh switch NAME       builds the configuration NAME of darwin/ and
#                             switches to it, granting Accessibility first
#   test.sh dotfiles VERSION  installs skhdrc and yabairc of dotfiles/VERSION
#   test.sh desktops N        adds desktops in Mission Control until N exist
#   test.sh press STAGE       presses cmd+2, cmd+3, and cmd+1, and records
#                             whether each switched desktops
#   test.sh yabai STAGE       focuses desktop 2 and back with yabai directly
#   test.sh window STAGE      sends a window to desktop 2 with cmd+alt+2
#
# Results go to out/results.txt as "STAGE KEYS switched|stayed ...", and
# state between commands to $RUNNER_TEMP.
set -euo pipefail
# The system's programs, which the job's PATH lacks
export PATH=/run/current-system/sw/bin:$PATH
flake=${FLAKE:?}
state=${RUNNER_TEMP:?}
space=$state/space
domain=gui/$(id -u)
command=$1
shift
mkdir -p out/shots

record() {
  echo "$*" | tee -a out/results.txt
}

index() {
  "$space" index | sed -n 's/^index=\([0-9-]*\) .*/\1/p'
}

# Waits up to 10 seconds for desktop $1
reached() {
  for _ in $(seq 20); do
    [[ $(index) == "$1" ]] && return 0
    sleep 0.5
  done
  return 1
}

ready() {
  for _ in $(seq 60); do
    if yabai -m query --spaces >/dev/null 2>&1 &&
      launchctl print "$domain/org.nixos.skhd" 2>/dev/null | grep -q 'state = running'; then
      return 0
    fi
    sleep 1
  done
  echo "yabai or skhd did not come up"
  yabai -m query --spaces || true
  for label in org.nixos.yabai org.nixos.skhd; do
    launchctl print "$domain/$label" || true
  done
  return 1
}

case $command in
switch)
  name=$1
  system=$state/system-$name
  nix build -L "$flake#darwinConfigurations.$name.system" -o "$system" 2>&1 |
    tee "out/build-$name.log" | tail -n 5
  # Accessibility for the binaries the agents run, before they start
  for bin in yabai skhd; do
    path=$(readlink -f "$system/sw/bin/$bin")
    for service in kTCCServiceAccessibility kTCCServiceListenEvent; do
      sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
        "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, flags)
         VALUES ('$service', '$path', 1, 2, 4, 1, 0);"
    done
  done
  sudo killall tccd || true
  killall tccd || true
  sudo "$system/sw/bin/darwin-rebuild" switch --flake "$flake#$name" 2>&1 | tee "out/switch-$name.log"
  test "$(readlink -f /run/current-system)" = "$(readlink -f "$system")"
  for label in org.nixos.yabai org.nixos.skhd; do
    launchctl kickstart -k "$domain/$label"
  done
  ready
  yabai --version | tee -a out/versions.txt
  skhd --version | tee -a out/versions.txt
  for label in org.nixos.yabai org.nixos.skhd; do
    launchctl print "$domain/$label" >"out/launchctl-$name-$label.txt" 2>&1 || true
  done
  defaults read com.apple.symbolichotkeys AppleSymbolicHotKeys >"out/symbolichotkeys-$name.txt" 2>&1 || true
  ;;
dotfiles)
  version=$1
  mkdir -p ~/.config/skhd ~/.config/yabai
  if [[ -f dotfiles/$version/.config/yabai/yabairc ]]; then
    cp "dotfiles/$version/.config/yabai/yabairc" ~/.config/yabai/yabairc
  fi
  cp "dotfiles/$version/.config/skhd/skhdrc" ~/.config/skhd/skhdrc
  if launchctl print "$domain/org.nixos.skhd" >/dev/null 2>&1; then
    launchctl kickstart -k "$domain/org.nixos.skhd"
    ready
  fi
  grep -n -E '^cmd - [1-6] ' ~/.config/skhd/skhdrc || echo "skhd binds no cmd - N"
  ;;
desktops)
  want=$1
  osascript ui/dump-dock.applescript >out/dock-closed.txt 2>&1 || true
  for attempt in $(seq $((want + 3))); do
    count=$("$space" index | sed -n 's/.*count=\([0-9]*\)/\1/p')
    echo "attempt $attempt: $count desktops"
    if ((count >= want)); then
      "$space" index | tee out/desktops.txt
      screencapture -x out/shots/desktops.png || true
      exit 0
    fi
    open -a "Mission Control"
    sleep 3
    if [[ $attempt == 1 ]]; then
      osascript ui/dump-dock.applescript >out/dock-mission-control.txt 2>&1 || true
      screencapture -x out/shots/mission-control.png || true
    fi
    osascript ui/add-desktop.applescript || true
    sleep 2
    # Else the + at the right end of the Spaces bar, where the screenshots of
    # run 47007958866 show it on a 1024 by 768 screen: 35 points from the
    # right edge and 72 from the top on macOS 26, and 27 and 101 on macOS 27
    read -r width _ < <("$space" screen)
    for spot in "35 72" "27 101"; do
      read -r right top <<<"$spot"
      if (($("$space" index | sed -n 's/.*count=\([0-9]*\)/\1/p') > count)); then
        break
      fi
      "$space" click $((width - right)) "$top"
      sleep 2
    done
    osascript -e 'tell application "System Events" to key code 53' || true
    sleep 2
  done
  "$space" index | tee out/desktops.txt
  # Two desktops are enough for cmd+2 and cmd+1, which is all that the
  # Spaces bar of macOS 27 lets the + add (run 47009944703)
  minimum=${2:-$want}
  if (($("$space" index | sed -n 's/.*count=\([0-9]*\)/\1/p') >= minimum)); then
    echo "settling for fewer desktops than $want"
    exit 0
  fi
  echo "could not add desktops"
  exit 1
  ;;
press)
  stage=$1
  digits=(2 1)
  if (($("$space" index | sed -n 's/.*count=\([0-9]*\)/\1/p') >= 3)); then
    digits=(2 3 1)
  fi
  for digit in "${digits[@]}"; do
    from=$(index)
    "$space" press "$digit" cmd
    if [[ $from == "$digit" ]]; then
      record "$stage cmd+$digit already $from"
    elif reached "$digit"; then
      record "$stage cmd+$digit switched $from->$digit"
    else
      record "$stage cmd+$digit stayed $from->$(index)"
    fi
    screencapture -x "out/shots/$stage-cmd$digit.png" || true
  done
  ;;
yabai)
  stage=$1
  from=$(index)
  set +e
  yabai -m space --focus 2 >"out/$stage-yabai-focus.txt" 2>&1
  status=$?
  set -e
  if reached 2; then
    record "$stage yabai-focus-2 switched $from->2 status=$status"
  else
    record "$stage yabai-focus-2 stayed $from->$(index) status=$status $(tr '\n' ' ' <"out/$stage-yabai-focus.txt")"
  fi
  yabai -m space --focus 1 >/dev/null 2>&1 || "$space" press 1 cmd
  reached 1 || true
  ;;
window)
  stage=$1
  open -a Calculator
  sleep 3
  before=$(yabai -m query --windows --window 2>/dev/null | sed -n 's/.*"space":\([0-9]*\).*/\1/p')
  "$space" press 2 cmd,alt
  sleep 2
  after=$(yabai -m query --windows --app Calculator 2>/dev/null | sed -n 's/.*"space":\([0-9]*\).*/\1/p' | head -n 1)
  record "$stage cmd+alt+2 window space ${before:-?}->${after:-?}"
  screencapture -x "out/shots/$stage-window.png" || true
  osascript -e 'tell application "Calculator" to quit' || true
  ;;
*)
  echo "unknown command $command"
  exit 2
  ;;
esac
