#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives the configurations of flake.nix through the copy that FLAKE names:
#
#   test.sh switch NAME [ARG]...    builds NAME and switches to it, passing
#                                   every ARG to Nix and darwin-rebuild
#   test.sh agent NAME [CONFIG_LINE]...
#                                   checks the agent that NAME loaded, its
#                                   arguments, and its configuration file
#   test.sh tap SUMMARY             waits for the tap of the agent
#   test.sh grant NAME SUMMARY      allows the agent's binary in TCC.db and
#                                   waits for the tap
#   test.sh observe NAME EXPECTED   compares rewritten events with EXPECTED
#   test.sh gone                    checks that no agent is left
#   test.sh leftover                checks that the agent is left running
#   test.sh refuse NAME PATTERN...  checks that NAME fails to evaluate with
#                                   every PATTERN in its error
#
# SUMMARY is what the daemon logs once its tap is installed.  Output goes to
# out/, and state between commands to $RUNNER_TEMP.
set -euo pipefail
flake=${FLAKE:?}
state=${RUNNER_TEMP:?}
label=io.yiyuzhou.scrollreversed
plist=~/Library/LaunchAgents/$label.plist
log=/tmp/scrollreversed.log
domain=gui/$(id -u)
command=$1
shift
mkdir -p out

key() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$plist"
}

fail() {
  echo "FAIL: $*"
  exit 1
}

pid() {
  launchctl print "$domain/$label" 2>/dev/null | awk '$1 == "pid" { print $3 }'
}

# Waits up to $2 seconds for the line $1 among the lines logged since the
# last switch
logged() {
  local offset
  offset=$(cat "$state/log-offset")
  for _ in $(seq "$2"); do
    if tail -n "+$((offset + 1))" "$log" 2>/dev/null | grep -qxF "$1"; then
      return 0
    fi
    sleep 1
  done
  return 1
}

case $command in
switch)
  name=$1
  shift
  count=$(($(cat "$state/switches" 2>/dev/null || echo 0) + 1))
  echo "$count" >"$state/switches"
  pid >"$state/pid-before" || true
  { [[ -f $log ]] && wc -l <"$log" || echo 0; } | tr -d ' ' >"$state/log-offset"
  nix build -L "$flake#darwinConfigurations.$name.system" -o "$state/system-$name" "$@" 2>&1 |
    tee "out/build-$count-$name.log" | tail -n 20
  sudo "$state/system-$name/sw/bin/darwin-rebuild" switch --flake "$flake#$name" "$@" 2>&1 |
    tee "out/switch-$count-$name.log"
  test "$(readlink -f /run/current-system)" = "$(readlink -f "$state/system-$name")"
  ;;
agent)
  name=$1
  shift
  plutil -p "$plist" | tee "out/$name-plist.txt"
  test "$(key Label)" = "$label"
  test "$(key LimitLoadToSessionType)" = Aqua
  test "$(key ProcessType)" = Interactive
  test "$(key RunAtLoad)" = true
  test "$(key KeepAlive)" = true
  test "$(key StandardErrorPath)" = "$log"
  # The binary of the installed package, on the generated file
  test "$(key ProgramArguments:0)" = "$(readlink -f /run/current-system/sw/bin/scrollreversed)"
  test "$(key ProgramArguments:1)" = --config
  config=$(key ProgramArguments:2)
  [[ $config == /nix/store/*-scrollreversed.toml ]]
  if key ProgramArguments:3 2>/dev/null; then
    fail "the agent has more arguments"
  fi
  echo "--- $config" | tee "out/$name-config.toml"
  tee -a "out/$name-config.toml" <"$config"
  for line in "$@"; do
    grep -qxF "$line" "$config"
  done
  test "$(grep -c . "$config")" -eq $#
  launchctl print "$domain/$label" | tee "out/$name-launchctl.txt"
  grep -q 'state = running' "out/$name-launchctl.txt"
  before=$(cat "$state/pid-before")
  after=$(pid)
  echo "pid before the switch: ${before:-none}, after: $after"
  test "$after" != "$before"
  defaults read -g com.apple.swipescrolldirection | tee "out/$name-natural.txt"
  test "$(cat "out/$name-natural.txt")" = 0
  ls -l /run/current-system/sw/share/man/man1/scrollreversed.1* \
    /run/current-system/sw/share/man/man5/scrollreversed.5*
  ;;
tap)
  logged "scrollreversed: version 0.1.0, reversing $1" 30 ||
    fail "the agent did not install its tap with: $1"
  ;;
grant)
  name=$1 summary=$2
  binary=$(key ProgramArguments:0)
  logged "scrollreversed: waiting for Accessibility access; allow $binary under System Settings > Privacy & Security > Accessibility" 30
  sleep 2
  screencapture -x "out/$name-prompt.png" || true
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
    "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, flags) VALUES ('kTCCServiceAccessibility', '$binary', 1, 2, 4, 1, 0);"
  # tccd rereads its database when it restarts
  sudo killall tccd
  if logged "scrollreversed: version 0.1.0, reversing $summary" 30; then
    echo "the agent restarted on its own after the grant" | tee "out/$name-grant.txt"
  else
    echo "the agent did not notice the grant; restarting it" | tee "out/$name-grant.txt"
    launchctl kickstart -k "$domain/$label"
    logged "scrollreversed: version 0.1.0, reversing $summary" 30 ||
      fail "the agent did not install its tap with: $summary"
  fi
  ;;
observe)
  name=$1 expected=$2
  build/observe/observe >"out/$name-observed.txt"
  cat "out/$name-observed.txt"
  diff -u "$expected" "out/$name-observed.txt"
  ;;
gone)
  test ! -e "$plist"
  if launchctl print "$domain/$label"; then
    fail "the agent is still loaded"
  fi
  if pgrep -lx scrollreversed; then
    fail "scrollreversed still runs"
  fi
  test ! -e /run/current-system/sw/bin/scrollreversed
  echo "no agent, process, or package is left"
  ;;
leftover)
  test -e "$plist" || fail "the property list is gone"
  launchctl print "$domain/$label" | grep 'state = running' || fail "the agent is not running"
  pgrep -lx scrollreversed
  echo "the agent is left running from $plist"
  ;;
refuse)
  name=$1
  shift
  if nix eval --raw "$flake#darwinConfigurations.$name.system.drvPath" >"out/refuse-$name.log" 2>&1; then
    cat "out/refuse-$name.log"
    fail "$name evaluated"
  fi
  cat "out/refuse-$name.log"
  for pattern in "$@"; do
    grep -qF "$pattern" "out/refuse-$name.log"
  done
  ;;
*)
  echo "unknown command: $command"
  exit 2
  ;;
esac
