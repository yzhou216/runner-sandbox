#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
set -euxo pipefail
# The Wayland block of platforms/linux.md, verbatim
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR WLR_BACKENDS=headless WLR_RENDERER=pixman \
  WLR_LIBINPUT_NO_DEVICES=1
chmod 700 "$XDG_RUNTIME_DIR"
unset WAYLAND_DISPLAY DISPLAY SWAYSOCK
printf 'output HEADLESS-1 resolution 1280x800\n' > sway.config
sway -c sway.config > sway.log 2>&1 &
until WAYLAND_DISPLAY=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 \
  -name 'wayland-[0-9]' -printf '%f' -quit) && [ -n "$WAYLAND_DISPLAY" ]; do
  sleep 0.1
done
SWAYSOCK=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -name 'sway-ipc.*.sock')
export WAYLAND_DISPLAY SWAYSOCK
until swaymsg -t get_version > /dev/null 2>&1; do sleep 0.5; done
grim screenshot.png
timeout -s INT 5 wf-recorder -D -f video.mp4 || [ $? -eq 124 ]
# Checks
wtype -s 300 hello
test -s screenshot.png
test -s video.mp4
! command -v ffprobe || ffprobe -v error -show_entries format=duration -of csv=p=0 video.mp4
swaymsg exit || true
