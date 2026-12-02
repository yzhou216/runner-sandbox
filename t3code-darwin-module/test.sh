#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives the configurations of flake.nix through the copy that FLAKE names:
#
#   test.sh switch NAME   builds NAME and switches to it
#   test.sh running       checks that the agent serves the web GUI as the
#                         runner, from its home, with Claude Code on its PATH
#   test.sh restart       kills the server and checks that launchd restarts it
#   test.sh gone          checks that the agent and its server are gone
#
# Output goes to out/, and state between commands to $RUNNER_TEMP.
set -euo pipefail
flake=${FLAKE:?}
state=${RUNNER_TEMP:?}
label=org.nixos.t3code
plist=~/Library/LaunchAgents/$label.plist
domain=gui/$(id -u)
url=http://127.0.0.1:3773/
command=$1
shift
mkdir -p out

pid() {
  launchctl print "$domain/$label" 2>/dev/null | awk '$1 == "pid" { print $3 }'
}

# Waits up to 180 seconds for the web GUI
serves() {
  for _ in $(seq 90); do
    if curl --fail -s --max-time 5 "$url" -o out/index.html && grep -qi '<html' out/index.html; then
      return 0
    fi
    sleep 2
  done
  return 1
}

case $command in
switch)
  name=$1
  nix build -L "$flake#darwinConfigurations.$name.system" -o "$state/system-$name" 2>&1 |
    tee "out/build-$name.log" | tail -n 20
  sudo "$state/system-$name/sw/bin/darwin-rebuild" switch --flake "$flake#$name" 2>&1 |
    tee "out/switch-$name.log"
  test "$(readlink -f /run/current-system)" = "$(readlink -f "$state/system-$name")"
  ;;
running)
  plutil -p "$plist" | tee out/plist.txt
  serves || { launchctl print "$domain/$label" | tee out/launchctl.txt; exit 1; }
  launchctl print "$domain/$label" | tee out/launchctl.txt
  pid=$(pid)
  test -n "$pid"
  echo "$pid" >"$state/pid"
  ps -o user=,command= -p "$pid" | tee out/process.txt
  test "$(ps -o user= -p "$pid" | tr -d ' ')" = runner
  # The script execs the wrapper, which execs node with the server
  grep -q 'serve --host 127.0.0.1 --port 3773' out/process.txt
  lsof -a -p "$pid" -d cwd -Fn | tee out/cwd.txt
  grep -qxF "n$HOME" out/cwd.txt
  ps -E -ww -o command= -p "$pid" | tr ' ' '\n' | grep '^PATH=' | tee out/path.txt
  grep -q 'claude-code' out/path.txt
  if [[ ${EXPECT_EXPORT:-} == 1 ]]; then
    # The system path of nix-darwin, with $HOME expanded by the start script
    grep -q ':/run/current-system/sw/bin:' out/path.txt
    grep -qF "$HOME/.nix-profile/bin" out/path.txt
    # shellcheck disable=SC2016
    if grep -qF '$HOME' out/path.txt; then exit 1; fi
  fi
  # What the children of the server get once T3 Code has read the PATH of
  # the login shell, as the resource monitor that it starts afterwards shows
  monitor=$(pgrep -f t3-resource-monitor | head -n 1)
  test -n "$monitor"
  ps -E -ww -o command= -p "$monitor" | tr ' ' '\n' | grep '^PATH=' | tee out/monitor-path.txt
  grep -q '/run/current-system/sw/bin' out/monitor-path.txt
  # The job's shell lacks the system profile, so check the link itself
  readlink -f /run/current-system/sw/bin/t3 | tee out/t3.txt
  grep -q -- '-t3code-0.1.8/bin/t3$' out/t3.txt
  ;;
restart)
  old=$(cat "$state/pid")
  kill "$old"
  for _ in $(seq 60); do
    new=$(pid)
    if [[ -n $new && $new != "$old" ]]; then
      break
    fi
    sleep 1
  done
  test -n "$new" && test "$new" != "$old"
  serves
  echo "restarted: $old -> $new" | tee out/restart.txt
  ;;
gone)
  test ! -e "$plist"
  if launchctl print "$domain/$label" >/dev/null 2>&1; then
    echo "FAIL: $label is still loaded"
    exit 1
  fi
  sleep 5
  if curl -s --max-time 5 "$url" >/dev/null; then
    echo "FAIL: something still serves $url"
    exit 1
  fi
  echo "gone" | tee out/gone.txt
  ;;
esac
