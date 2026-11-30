#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs a makima binary with a fake systemctl, whose `--user
# show-environment` prints the file $work/user-env, and changes that file
# as a graphical login and logout would.  Each call of the fake systemctl
# also saves the environment that makima gave it, which is the process
# environment of makima at that moment.  From the session
# flake/2026-11-30-makima-session-env of the sandbox, with step 6b, in
# which the user manager gets the XDG_CURRENT_DESKTOP of sway under UWSM.
#
# Usage: smoke.sh <makima binary> <result directory> <mode>
#
# Mode `base` only checks that makima exits without a session type, as
# release 0.10.3 does.  Modes `list` and `whole` run every step of
# cyber-sushi/makima#68 and expect sway:wlroots to mean sway (`list`, with
# the change of this session) or an unsupported compositor (`whole`).
set -euo pipefail

bin=$(realpath "$1")
out=$(realpath -m "$2")
mode=$3
mkdir -p "$out"
work=$(mktemp -d)
mkdir -p "$work/bin" "$work/config" "$work/seen"
log=$out/makima.log
: >"$log"

cat >"$work/bin/systemctl" <<EOF
#!/bin/sh
[ "\$1 \$2" = "--user show-environment" ] || exit 2
n=\$(ls "$work/seen" | wc -l)
env | sort >"$work/seen/\$(printf %04d "\$n")"
if [ -e "$work/fail" ]; then
  echo "Failed to connect to bus: No such file or directory" >&2
  exit 1
fi
cat "$work/user-env"
EOF
chmod +x "$work/bin/systemctl"
printf '[remap]\nKEY_CAPSLOCK = ["KEY_LEFTCTRL"]\n' >"$work/config/No Such Keyboard.toml"

note() { echo "== $*" | tee -a "$out/steps.txt"; }
fail() {
  echo "FAILED: $*" | tee -a "$out/steps.txt"
  cp -r "$work/seen" "$out/seen"
  exit 1
}
count() { grep -c -F -- "$1" "$log" || true; }
# Waits up to 15 s, three reads of the user environment, until the
# log has n lines with the text
wait_count() {
  local text=$1 n=$2
  for _ in $(seq 30); do
    [ "$(count "$text")" -ge "$n" ] && return 0
    sleep 0.5
  done
  fail "expected $n lines with '$text', got $(count "$text")"
}
alive() { kill -0 "$pid" 2>/dev/null || fail "makima exited: $(tail -n 5 "$log")"; }
# Environment of makima at the latest read
latest() { ls "$work/seen" | tail -n 1 | sed "s|^|$work/seen/|"; }
seen_var() { grep "^$1=" "$(latest)" | cut -d= -f2- || true; }

start() {
  : >"$work/user-env"
  # Only what a system service with User= gets, plus a fake bus
  env -i HOME="$work" USER=nobody LANG=C.UTF-8 \
    PATH="$work/bin:/usr/bin:/bin" \
    MAKIMA_CONFIG="$work/config" \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent \
    "$@" "$bin" >>"$log" 2>&1 &
  pid=$!
}

NO_SESSION="unable to retrieve the session type"
REINIT="Reinitializing"

if [ "$mode" = base ]; then
  note "base: no session type"
  start
  for _ in $(seq 20); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.5
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    fail "makima 0.10.3 kept running without a session type"
  fi
  grep -q "Exiting Makima" "$log" || fail "no 'Exiting Makima'"
  note "base: exited as expected"
  exit 0
fi

note "1. no session type: makima keeps running"
start EXPLICIT=from-process
wait_count "$NO_SESSION" 1
sleep 7
alive
[ "$(count "$REINIT")" = 0 ] || fail "reinitialized without a change"
! grep -q "Exiting Makima" "$log" || fail "makima printed 'Exiting Makima'"

note "2. a sway session exports its variables"
printf 'XDG_SESSION_TYPE=wayland\nWAYLAND_DISPLAY=wayland-1\nXDG_CURRENT_DESKTOP=sway\nSWAYSOCK=/run/sway-1.sock\nPATH=/user/bin\nEXPLICIT=from-user-manager\n' >"$work/user-env"
wait_count "Running on sway, per application bindings enabled." 1
wait_count "$REINIT" 1
alive

note "3. nothing changes for 12 s: no reinitialization"
sleep 12
[ "$(count "$REINIT")" = 1 ] || fail "reinitialized $(count "$REINIT") times"
[ "$(seen_var WAYLAND_DISPLAY)" = wayland-1 ] || fail "WAYLAND_DISPLAY=$(seen_var WAYLAND_DISPLAY)"
[ "$(seen_var SWAYSOCK)" = /run/sway-1.sock ] || fail "SWAYSOCK=$(seen_var SWAYSOCK)"
[ "$(seen_var EXPLICIT)" = from-process ] || fail "EXPLICIT=$(seen_var EXPLICIT), the user manager overrode it"
[ "$(seen_var PATH)" = "/user/bin:$work/bin:/usr/bin:/bin" ] || fail "PATH=$(seen_var PATH)"
[ "$(seen_var MAKIMA_CONFIG)" = "$work/config" ] || fail "MAKIMA_CONFIG lost"

note "4. a new sway session with only WAYLAND_DISPLAY and a new socket"
printf 'WAYLAND_DISPLAY=wayland-2\nXDG_CURRENT_DESKTOP=sway\nSWAYSOCK=/run/sway-2.sock\nPATH=/user/bin\n' >"$work/user-env"
wait_count "Running on sway, per application bindings enabled." 2
wait_count "$REINIT" 2
sleep 6
[ "$(seen_var SWAYSOCK)" = /run/sway-2.sock ] || fail "SWAYSOCK=$(seen_var SWAYSOCK), not refreshed"
[ -z "$(seen_var XDG_SESSION_TYPE)" ] || fail "XDG_SESSION_TYPE=$(seen_var XDG_SESSION_TYPE) stayed after the user manager dropped it"

note "5. an unsupported compositor"
printf 'XDG_SESSION_TYPE=wayland\nWAYLAND_DISPLAY=wayland-1\nXDG_CURRENT_DESKTOP=river\n' >"$work/user-env"
wait_count "unsupported compositor: river" 1
wait_count "$REINIT" 3

note "6. an X11 session"
printf 'XDG_SESSION_TYPE=x11\nDISPLAY=:0\n' >"$work/user-env"
wait_count "Running on X11, per application bindings enabled." 1
wait_count "$REINIT" 4

note "6b. sway under UWSM, whose XDG_CURRENT_DESKTOP is sway:wlroots ($mode)"
printf 'XDG_SESSION_TYPE=wayland\nWAYLAND_DISPLAY=wayland-1\nXDG_CURRENT_DESKTOP=sway:wlroots\nSWAYSOCK=/run/sway-3.sock\n' >"$work/user-env"
wait_count "$REINIT" 5
sleep 1
case $mode in
  list)
    [ "$(count "Running on sway, per application bindings enabled.")" = 3 ] ||
      fail "expected a third 'Running on sway', got $(count "Running on sway")"
    [ "$(count "unsupported compositor: sway:wlroots")" = 0 ] || fail "sway:wlroots called unsupported"
    ;;
  whole)
    [ "$(count "Running on sway, per application bindings enabled.")" = 2 ] || fail "sway:wlroots taken for sway"
    [ "$(count "unsupported compositor: sway:wlroots")" = 1 ] || fail "no 'unsupported compositor: sway:wlroots'"
    ;;
  *) fail "unknown mode $mode" ;;
esac
# The next read shows the environment that makima copied from this one
sleep 6
[ "$(seen_var XDG_CURRENT_DESKTOP)" = sway:wlroots ] || fail "XDG_CURRENT_DESKTOP=$(seen_var XDG_CURRENT_DESKTOP)"

note "7. the user manager goes away"
touch "$work/fail"
wait_count "$NO_SESSION" 2
wait_count "$REINIT" 6
sleep 6
for v in XDG_SESSION_TYPE DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP SWAYSOCK; do
  [ -z "$(seen_var "$v")" ] || fail "$v=$(seen_var "$v") stayed"
done
[ "$(seen_var PATH)" = "$work/bin:/usr/bin:/bin" ] || fail "PATH=$(seen_var PATH)"
[ "$(seen_var EXPLICIT)" = from-process ] || fail "EXPLICIT=$(seen_var EXPLICIT)"

note "8. it comes back with no session: no reinitialization"
rm "$work/fail"
: >"$work/user-env"
sleep 12
[ "$(count "$REINIT")" = 6 ] || fail "reinitialized $(count "$REINIT") times"
alive
kill "$pid"
wait "$pid" || true

note "9. a session type set on the process wins over the user manager"
: >"$log"
start XDG_SESSION_TYPE=tty
sleep 3
printf 'XDG_SESSION_TYPE=wayland\nWAYLAND_DISPLAY=wayland-1\nXDG_CURRENT_DESKTOP=sway\n' >"$work/user-env"
sleep 12
alive
[ "$(count "Running on")" = 0 ] || fail "makima took the session type of the user manager over its own"
[ "$(seen_var XDG_SESSION_TYPE)" = tty ] || fail "XDG_SESSION_TYPE=$(seen_var XDG_SESSION_TYPE)"
kill "$pid"
wait "$pid" || true

note "reads of the user environment: $(ls "$work/seen" | wc -l)"
cp -r "$work/seen" "$out/seen"
note "passed"
