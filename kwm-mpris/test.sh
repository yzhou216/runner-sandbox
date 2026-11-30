#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs the dotfiles' kwm/mpris against mpv with its MPRIS script on a
# private session bus, and checks that PlayPause toggles the playback
# status and that Previous, Next and a run without a player succeed.
# Usage, inside dbus-run-session: test.sh <mpv> <mpris>
set -euo pipefail
mpv=$1 mpris=$2
status() {
  busctl --user get-property "$player" /org/mpris/MediaPlayer2 \
    org.mpris.MediaPlayer2.Player PlaybackStatus
}

# Without a player the script does nothing and succeeds
"$mpris" PlayPause
echo "PASS: no player"

"$mpv" --no-config --no-video --ao=null --idle=once \
  'av://lavfi:sine=frequency=440:duration=600' \
  'av://lavfi:sine=frequency=880:duration=600' > mpv.log 2>&1 &
for _ in $(seq 100); do
  player=$(busctl --user --no-legend list |
    awk '$1 ~ /^org\.mpris\.MediaPlayer2\./ { print $1; exit }')
  [ -n "$player" ] && [ "$(status)" = 's "Playing"' ] && break
  sleep 0.2
done
echo "player: $player, $(status)"
[ "$(status)" = 's "Playing"' ]

"$mpris" PlayPause
sleep 1
echo "after PlayPause: $(status)"
[ "$(status)" = 's "Paused"' ]
"$mpris" PlayPause
sleep 1
echo "after PlayPause again: $(status)"
[ "$(status)" = 's "Playing"' ]

title() {
  busctl --user get-property "$player" /org/mpris/MediaPlayer2 \
    org.mpris.MediaPlayer2.Player Metadata |
    grep -o 'sine=frequency=[0-9]*' | head -n 1
}
echo "playing: $(title)"
"$mpris" Next
sleep 1
echo "after Next: $(title)"
[ "$(title)" = sine=frequency=880 ]
"$mpris" Previous
sleep 1
echo "after Previous: $(title)"
[ "$(title)" = sine=frequency=440 ]
echo PASS
