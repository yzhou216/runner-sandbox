#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Starts a makima binary once for each value of XDG_CURRENT_DESKTOP below,
# set on the process as a session would set it, and checks the server
# that makima reports at startup.  A fake systemctl gives an empty user
# environment, and kdotool is not installed, so KDE is reported without
# it.  Each case runs makima for about two seconds, then stops it.
#
# Usage: desktop.sh <makima binary> <result directory> <list|whole>
#
# Mode `list` expects the change of this session: the first supported
# compositor among the entries of the list.  Mode `whole` expects
# release 0.10.3, which compares the whole value.
set -euo pipefail

bin=$(realpath "$1")
out=$(realpath -m "$2")
mode=$3
mkdir -p "$out"
work=$(mktemp -d)
mkdir -p "$work/bin" "$work/config"
printf '#!/bin/sh\nexit 0\n' >"$work/bin/systemctl"
chmod +x "$work/bin/systemctl"
printf '[remap]\nKEY_CAPSLOCK = ["KEY_LEFTCTRL"]\n' >"$work/config/No Such Keyboard.toml"
! command -v kdotool >/dev/null || { echo "kdotool is installed" >&2; exit 2; }

SWAY="Running on sway, per application bindings enabled."
KDE="Running on KDE but kdotool doesn't seem to be installed."
unsupported() { echo "Warning: unsupported compositor: $1, won't be able to change bindings according to the active window."; }

# Session type, XDG_CURRENT_DESKTOP (- for unset), first line about the
# server in mode list, and in mode whole
cases=(
  "wayland|sway|$SWAY|$SWAY"
  "wayland|sway:wlroots|$SWAY|$(unsupported sway:wlroots)"
  "wayland|wlroots:sway|$SWAY|$(unsupported wlroots:sway)"
  "wayland|Hyprland:sway|Running on Hyprland, per application bindings enabled.|$(unsupported Hyprland:sway)"
  "wayland|sway:Hyprland|$SWAY|$(unsupported sway:Hyprland)"
  "wayland|niri:GNOME|Running on niri, per application bindings enabled.|$(unsupported niri:GNOME)"
  "wayland|KDE|$KDE|$KDE"
  "wayland|KDE:sway|$KDE|$(unsupported KDE:sway)"
  "wayland|ubuntu:GNOME|$(unsupported ubuntu:GNOME)|$(unsupported ubuntu:GNOME)"
  "wayland|river|$(unsupported river)|$(unsupported river)"
  "wayland|Sway:wlroots|$(unsupported Sway:wlroots)|$(unsupported Sway:wlroots)"
  "wayland||$(unsupported '')|$(unsupported '')"
  "wayland|-|Warning: unable to retrieve the current desktop based on XDG_CURRENT_DESKTOP env var.|Warning: unable to retrieve the current desktop based on XDG_CURRENT_DESKTOP env var."
  "x11|sway:wlroots|Running on X11, per application bindings enabled.|Running on X11, per application bindings enabled."
)

status=0
i=0
for c in "${cases[@]}"; do
  IFS='|' read -r session desktop list whole <<<"$c"
  case $mode in
    list) want=$list ;;
    whole) want=$whole ;;
    *) echo "unknown mode $mode" >&2; exit 2 ;;
  esac
  i=$((i + 1))
  log=$out/case-$i.log
  vars=(HOME="$work" USER=nobody LANG=C.UTF-8 PATH="$work/bin:/usr/bin:/bin"
    MAKIMA_CONFIG="$work/config" DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent
    XDG_SESSION_TYPE="$session" WAYLAND_DISPLAY=wayland-1)
  [ "$desktop" = - ] || vars+=(XDG_CURRENT_DESKTOP="$desktop")
  env -i "${vars[@]}" "$bin" >"$log" 2>&1 &
  pid=$!
  sleep 2
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  # The first line that names the server, which set_environment prints
  got=$(grep -m1 -E '^(Running on|Warning: unsupported compositor|Warning: unable to retrieve the current desktop)' "$log" || true)
  lines=$(grep -cE '^(Running on|Warning: unsupported compositor|Warning: unable to retrieve)' "$log" || true)
  if [ "$got" = "$want" ] && [ "$lines" = 1 ]; then
    echo "ok   $session '$desktop': $got" | tee -a "$out/desktop.txt"
  else
    echo "FAIL $session '$desktop': got '$got' ($lines lines), want '$want'" | tee -a "$out/desktop.txt"
    status=1
  fi
done
exit "$status"
