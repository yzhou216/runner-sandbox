#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives skhd, yabai, and the desktops of the runner:
#
#   test.sh switch NAME     builds the configuration NAME of darwin/ and
#                           switches to it, granting the permissions first
#   test.sh dotfiles        installs the configs of dotfiles/ in ~/.config
#   test.sh desktops N MIN  adds desktops in Mission Control until N exist,
#                           settling for MIN
#   test.sh windows         opens the Alacritty windows that the bindings act on
#   test.sh bindings        presses each binding and checks what it did
#   test.sh session         presses the bindings that log out and lock
#
# Results go to out/results.txt as "PASS|FAIL|INFO NAME DETAIL", and state
# between commands to $RUNNER_TEMP.
set -uo pipefail
# The system's programs, which the job's PATH lacks
export PATH=/run/current-system/sw/bin:$PATH
state=${RUNNER_TEMP:?}
desk=$state/desk
domain=gui/$(id -u)
command=$1
shift
mkdir -p out/shots

record() {
  echo "$*" | tee -a out/results.txt
}

# check NAME DETAIL CONDITION...: records whether the condition holds
check() {
  local name=$1 detail=$2
  shift 2
  if "$@"; then
    record "PASS $name $detail"
  else
    record "FAIL $name $detail"
  fi
}

shot() {
  screencapture -x "out/shots/$1.png" || true
}

press() {
  echo "press $*" >>/tmp/skhd.log
  "$desk" press "$@"
  sleep "${PAUSE:-1.5}"
}

# Waits up to 10 seconds for the shell condition $1 to hold
wait_for() {
  local _
  for _ in $(seq 20); do
    eval "$1" && return 0
    sleep 0.5
  done
  return 1
}

count() {
  "$desk" index | sed -n 's/.*count=\([0-9]*\)/\1/p'
}

index() {
  "$desk" index | sed -n 's/^index=\([0-9-]*\) .*/\1/p'
}

focused() {
  yabai -m query --windows --window 2>/dev/null | jq -r '.id // empty'
}

# Window frame as "x y w h", in whole points
frame() {
  yabai -m query --windows --window "$1" | jq -r '.frame | [.x, .y, .w, .h] | map(round + 0) | join(" ")'
}

window() {
  yabai -m query --windows --window "$1" | jq -r ".[\"$2\"]"
}

layout() {
  yabai -m query --spaces --space | jq -r .type
}

display_frame() {
  yabai -m query --displays --display | jq -r '.frame | [.x, .y, .w, .h] | map(round + 0) | join(" ")'
}

# Windows of Alacritty on the current space, by id
terminals() {
  yabai -m query --windows --space | jq -r '[.[] | select((.app | ascii_downcase) == "alacritty" and ."is-floating" == false)] | sort_by(.id) | .[].id'
}

largest() {
  yabai -m query --windows --window largest | jq -r .id
}

# A tiled window other than the largest
small() {
  local id big
  big=$(largest)
  for id in $(terminals); do
    [[ $id != "$big" ]] && echo "$id" && return
  done
}

near() {
  local a=$1 b=$2 tolerance=${3:-2}
  ((a - b <= tolerance && b - a <= tolerance))
}

ready() {
  local _
  for _ in $(seq 60); do
    if yabai -m query --spaces >/dev/null 2>&1 &&
      launchctl print "$domain/org.nixos.skhd" 2>/dev/null | grep -q 'state = running'; then
      return 0
    fi
    sleep 1
  done
  echo "yabai or skhd did not come up"
  for label in org.nixos.yabai org.nixos.skhd org.nixos.sketchybar; do
    launchctl print "$domain/$label" || true
  done
  return 1
}

grant() {
  local service=$1 path=$2
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
    "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, flags)
     VALUES ('$service', '$path', 1, 2, 4, 1, 0);"
}

# Lets a program send Apple events to an app, in the user's database, which
# only root can open on macOS 27 (run 47093514636)
grant_events() {
  local path=$1 bundle=$2 sql
  sql="INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version,
       indirect_object_identifier_type, indirect_object_identifier, flags)
     VALUES ('kTCCServiceAppleEvents', '$path', 1, 2, 3, 1, 0, '$bundle', 0);"
  sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "$sql" ||
    sudo sqlite3 "$HOME/Library/Application Support/com.apple.TCC/TCC.db" "$sql"
}

# Clicks Allow on a consent dialog of macOS, where one is up, such as the
# one for Apple events (run 47093514636) or for the screen capture of skhd
# (run 47097503203)
allow_prompt() {
  [[ -n $("$desk" windows UserNotificationCenter) ]] || return 1
  shot "prompt-$1"
  record "INFO prompt $1 asked for consent: $("$desk" allow || echo "no Allow found")"
  sleep 2
}

case $command in
switch)
  set -e
  name=$1
  flake=${FLAKE:?}
  system=$state/system-$name
  nix build -L "$flake#darwinConfigurations.$name.system" -o "$system" 2>&1 |
    tee "out/build-$name.log" | tail -n 5
  for bin in yabai skhd sketchybar borders alacritty; do
    path=$(readlink -f "$system/sw/bin/$bin")
    for service in kTCCServiceAccessibility kTCCServiceListenEvent kTCCServicePostEvent kTCCServiceScreenCapture; do
      grant "$service" "$path"
    done
    for bundle in com.apple.systemevents com.apple.loginwindow; do
      grant_events "$path" "$bundle" || echo "cannot grant $path Apple events to $bundle"
    done
  done
  sudo killall tccd || true
  killall tccd || true
  sudo "$system/sw/bin/darwin-rebuild" switch --flake "$flake#$name" 2>&1 | tee "out/switch-$name.log"
  test "$(readlink -f /run/current-system)" = "$(readlink -f "$system")"
  for label in org.nixos.yabai org.nixos.skhd org.nixos.sketchybar; do
    launchctl kickstart -k "$domain/$label" || true
  done
  ready
  {
    yabai --version
    skhd --version
    sketchybar --version
  } | tee -a out/versions.txt
  defaults read com.apple.symbolichotkeys AppleSymbolicHotKeys >"out/symbolichotkeys-$name.txt" 2>&1 || true
  defaults read com.apple.universalaccess >"out/universalaccess-$name.txt" 2>&1 || true
  ;;
dotfiles)
  set -e
  mkdir -p ~/.config
  for config in skhd yabai borders sketchybar; do
    rm -rf ~/.config/"$config"
    cp -R "dotfiles/.config/$config" ~/.config/
  done
  ls -lR ~/.config/skhd
  if launchctl print "$domain/org.nixos.skhd" >/dev/null 2>&1; then
    for label in org.nixos.yabai org.nixos.skhd org.nixos.sketchybar; do
      launchctl kickstart -k "$domain/$label" || true
    done
    ready
  fi
  ;;
desktops)
  want=$1
  minimum=${2:-$want}
  for attempt in $(seq $((want + 3))); do
    have=$(count)
    echo "attempt $attempt: $have desktops"
    ((have >= want)) && break
    open -a "Mission Control"
    sleep 3
    [[ $attempt == 1 ]] && shot mission-control
    osascript ui/add-desktop.applescript || true
    sleep 2
    # Else the + at the end of the Spaces bar away from the Dock: 35 points
    # from the edge and 72 from the top on macOS 26, and 27 and 101 on macOS
    # 27 (session dotfiles/2026-12-03-yabai-space-focus), and at the left end
    # with the Dock on the right, as defaults.nix puts it (26 and 101 on
    # macOS 27, run 47088160375)
    read -r width _ < <("$desk" screen)
    for spot in "26 101" "35 72" "$((width - 35)) 72" "$((width - 27)) 101"; do
      read -r x y <<<"$spot"
      (($(count) > have)) && break
      "$desk" click "$x" "$y"
      sleep 2
    done
    osascript -e 'tell application "System Events" to key code 53' || true
    sleep 2
  done
  "$desk" index | tee out/desktops.txt
  (($(count) >= minimum))
  ;;
windows)
  # Desktop 1, with two windows opened here and one by cmd - return later
  press 1 cmd
  for _ in 1 2; do
    open -n -a "/Applications/Nix Apps/Alacritty.app" || (nohup alacritty >/dev/null 2>&1 &)
    sleep 4
  done
  wait_for "[[ \$(terminals | wc -l) -ge 2 ]]"
  yabai -m query --windows --space | jq -c '.[] | {id, app, frame, "is-floating"}' | tee out/windows.txt
  shot windows
  ;;
bindings)
  if grep -i 'error\|unknown\|expected' /tmp/skhd.log | grep -v '^press'; then
    record "FAIL skhd-config skhd reported errors"
  else
    record "PASS skhd-config no errors in the log of skhd"
  fi
  read -r dx dy dw dh <<<"$(display_frame)"
  echo "display $dx $dy $dw $dh"

  # cmd - return: a third window
  before=$(terminals | wc -l)
  press return cmd
  wait_for "[[ \$(terminals | wc -l) -gt $before ]]"
  check terminal "$before->$(terminals | wc -l) windows" test "$(terminals | wc -l)" -gt "$before"
  sleep 2
  shot terminal
  # bash 3.2 of macOS has no mapfile
  ids=()
  while read -r id; do ids+=("$id"); done < <(terminals)
  echo "windows: ${ids[*]}, largest $(largest)"

  # cmd - j and cmd - k: next and previous, wrapping around
  yabai -m window --focus first
  start=$(focused)
  next=$(yabai -m query --windows --window next | jq -r .id)
  press j cmd
  check focus-next "$start->$(focused), want $next" test "$(focused)" = "$next"
  press k cmd
  check focus-prev "->$(focused), want $start" test "$(focused)" = "$start"
  yabai -m window --focus last
  last=$(focused)
  press j cmd
  check focus-wrap "$last->$(focused), want $start" test "$(focused)" = "$start"
  yabai -m window --focus first
  press k cmd
  check focus-wrap-back "$start->$(focused), want $last" test "$(focused)" = "$last"

  # cmd + alt - j and k: swap with the next and back
  yabai -m window --focus first
  first=$(focused)
  next=$(yabai -m query --windows --window next | jq -r .id)
  before=$(frame "$first")
  other=$(frame "$next")
  press j cmd,alt
  check swap-next "$first [$before] now [$(frame "$first")], want [$other]" test "$(frame "$first")" = "$other"
  shot swap-next
  press k cmd,alt
  check swap-prev "$first now [$(frame "$first")], want [$before]" test "$(frame "$first")" = "$before"

  # cmd + ctrl - h and l: the largest window, and back
  big=$(largest)
  little=$(small)
  yabai -m window --focus "$big"
  yabai -m window --focus "$little"
  press h cmd,ctrl
  check focus-master "$little->$(focused), want $big" test "$(focused)" = "$big"
  press l cmd,ctrl
  check focus-master-back "->$(focused), want $little" test "$(focused)" = "$little"

  # cmd + alt - return: swap with the largest window, and back
  big_frame=$(frame "$big")
  little_frame=$(frame "$little")
  press return cmd,alt
  check zoom "$little [$little_frame] now [$(frame "$little")], want [$big_frame]" test "$(frame "$little")" = "$big_frame"
  shot zoom
  press return cmd,alt
  check zoom-back "$little now [$(frame "$little")], want [$little_frame]" test "$(frame "$little")" = "$little_frame"

  # cmd - f: fullscreen over the padding and the bar, from edge to edge and
  # down to the bottom; yabai leaves the room of the menu bar (run
  # 47093514636)
  yabai -m window --focus "$little"
  before=$(frame "$little")
  press f cmd
  read -r x y w h <<<"$(frame "$little")"
  check fullscreen "[$before] now [$x $y $w $h], want x $dx, width $dw, bottom $((dy + dh))" \
    test "$x $w $((y + h))" = "$dx $dw $((dy + dh))"
  shot fullscreen
  press f cmd
  check fullscreen-off "now [$(frame "$little")], want [$before]" test "$(frame "$little")" = "$before"

  # cmd + ctrl - m: maximize inside the padding and the bar
  press m cmd,ctrl
  check maximize "has-fullscreen-zoom $(window "$little" has-fullscreen-zoom), frame [$(frame "$little")]" \
    test "$(window "$little" has-fullscreen-zoom)" = true
  shot maximize
  press m cmd,ctrl
  check maximize-off "has-fullscreen-zoom $(window "$little" has-fullscreen-zoom)" \
    test "$(window "$little" has-fullscreen-zoom)" = false

  # cmd - m and cmd + alt - f: monocle (stack) and float layouts, and back
  press m cmd
  check monocle "layout $(layout)" test "$(layout)" = stack
  shot monocle
  press m cmd
  check monocle-off "layout $(layout)" test "$(layout)" = bsp
  press f cmd,alt
  check float-layout "layout $(layout)" test "$(layout)" = float
  press f cmd,alt
  check float-layout-off "layout $(layout)" test "$(layout)" = bsp

  # cmd + alt - g: rotate the tree, and four times back
  before=$(for id in "${ids[@]}"; do frame "$id"; done)
  press g cmd,alt
  after=$(for id in "${ids[@]}"; do frame "$id"; done)
  check rotate "frames changed" test "$before" != "$after"
  shot rotate
  PAUSE=1 press g cmd,alt
  PAUSE=1 press g cmd,alt
  press g cmd,alt
  after=$(for id in "${ids[@]}"; do frame "$id"; done)
  check rotate-back "frames as before" test "$before" = "$after"

  # cmd + alt - equal and minus: the narrowest gap between two tiled windows
  # side by side
  gap() {
    yabai -m query --windows --space | jq -r '
      [.[] | select((.app | ascii_downcase) == "alacritty" and ."is-floating" == false) | .frame] as $f
      | [$f[] as $a | $f[] as $b | select($b.x > $a.x + $a.w - 1) | $b.x - ($a.x + $a.w)]
      | min | round'
  }
  before=$(gap)
  for _ in 1 2 3; do PAUSE=0.7 press equal cmd,alt; done
  sleep 1
  check gap-wider "$before->$(gap), want $((before + 3))" near "$(gap)" $((before + 3)) 1
  shot gap-wider
  for _ in 1 2 3; do PAUSE=0.7 press minus cmd,alt; done
  sleep 1
  check gap-narrower "->$(gap), want $before" near "$(gap)" "$before" 1

  # cmd - b: hide the bar and take its room, and back
  hidden() {
    sketchybar --query bar | jq -r .hidden
  }
  bar_before="$(yabai -m config external_bar) $(hidden)"
  press b cmd
  check bar-hide "[$bar_before] now [$(yabai -m config external_bar) $(hidden)]" \
    test "$(yabai -m config external_bar) $(hidden)" = "main:0:0 on"
  shot bar-hidden
  press b cmd
  check bar-show "now [$(yabai -m config external_bar) $(hidden)]" \
    test "$(yabai -m config external_bar) $(hidden)" = "main:25:0 off"
  sketchybar --query bar >out/sketchybar-bar.json 2>&1 || true

  # cmd + ctrl - f: floating mode, on a window floated and centered first
  yabai -m window --focus "$little"
  yabai -m window --toggle float
  yabai -m window --grid 4:4:1:1:2:2
  sleep 1
  read -r x y w h <<<"$(frame "$little")"
  press f cmd,ctrl
  shot floating-mode
  press l cmd
  read -r x2 y2 w2 h2 <<<"$(frame "$little")"
  check float-move "x $x->$x2, want $((x + 20))" near "$x2" $((x + 20))
  press j cmd,ctrl
  read -r x3 y3 w3 h3 <<<"$(frame "$little")"
  check float-resize "h $h2->$h3, want $((h2 + 20))" near "$h3" $((h2 + 20))
  press h cmd,alt
  read -r x4 y4 w4 h4 <<<"$(frame "$little")"
  check snap-left "x $x4, want $((dx + 3))" near "$x4" $((dx + 3))
  press k cmd,alt
  read -r x4 y4 w4 h4 <<<"$(frame "$little")"
  check snap-top "y $y4, want $((dy + 25 + 3))" near "$y4" $((dy + 25 + 3))
  press l cmd,alt
  read -r x4 y4 w4 h4 <<<"$(frame "$little")"
  check snap-right "x+w $((x4 + w4)), want $((dx + dw - 3))" near $((x4 + w4)) $((dx + dw - 3))
  press j cmd,alt
  read -r x4 y4 w4 h4 <<<"$(frame "$little")"
  check snap-bottom "y+h $((y4 + h4)), want $((dy + dh - 3))" near $((y4 + h4)) $((dy + dh - 3))
  shot floating-snapped
  press escape -
  # Back in the default mode, cmd - m switches the layout again
  press m cmd
  check floating-mode-exit "layout $(layout) after escape and cmd - m" test "$(layout)" = stack
  press m cmd
  yabai -m window "$little" --toggle float
  shot floating-mode-left

  # cmd - f11: passthrough mode, where cmd - m reaches the app
  press f11 cmd
  shot passthrough
  press m cmd
  check passthrough "layout $(layout) after cmd - m" test "$(layout)" = bsp
  press f11 cmd
  press m cmd
  check passthrough-exit "layout $(layout) after cmd - m" test "$(layout)" = stack
  press m cmd

  # cmd + alt - 2, quote and semicolon: send the window to desktop 2, the
  # next and the previous
  yabai -m window --focus "$little"
  press 2 cmd,alt
  check send-2 "window $little on space $(window "$little" space), desktop $(index)" test "$(window "$little" space)" = 2
  yabai -m window "$little" --space 1
  yabai -m window --focus "$little"
  press quote cmd,alt
  check send-next "window $little on space $(window "$little" space)" test "$(window "$little" space)" = 2
  press 2 cmd
  wait_for "[[ \$(index) == 2 ]]"
  yabai -m window --focus "$little"
  press semicolon cmd,alt
  check send-prev "window $little on space $(window "$little" space)" test "$(window "$little" space)" = 1
  press 1 cmd
  wait_for "[[ \$(index) == 1 ]]"

  # cmd - quote and semicolon: the next and previous desktop, from macOS
  press quote cmd
  wait_for "[[ \$(index) == 2 ]]"
  check desktop-next "desktop $(index), want 2" test "$(index)" = 2
  shot desktop-next
  press semicolon cmd
  wait_for "[[ \$(index) == 1 ]]"
  check desktop-prev "desktop $(index), want 1" test "$(index)" = 1
  press 2 cmd
  wait_for "[[ \$(index) == 2 ]]"
  check desktop-2 "desktop $(index), want 2" test "$(index)" = 2
  press 1 cmd
  wait_for "[[ \$(index) == 1 ]]"
  check desktop-1 "desktop $(index), want 1" test "$(index)" = 1

  # A click on the space item of desktop 2 in sketchybar, and of desktop 1
  click_space() {
    local x y w h height
    read -r x y w h <<<"$(sketchybar --query "space.$1" |
      jq -r '.bounding_rects | to_entries[0].value | (.origin + .size) | map(round + 0) | join(" ")')"
    read -r _ height < <("$desk" screen)
    # Bounding rects may count from the bottom of the screen
    ((y > height / 2)) && y=$((height - y - h))
    echo "click space.$1 at $((x + w / 2)) $((y + h / 2))"
    "$desk" click $((x + w / 2)) $((y + h / 2))
  }
  sketchybar --query space.2 >out/sketchybar-space-2.json 2>&1
  click_space 2
  wait_for "[[ \$(index) == 2 ]]"
  check bar-click-2 "desktop $(index), want 2" test "$(index)" = 2
  shot bar-click-2
  click_space 1
  wait_for "[[ \$(index) == 1 ]]"
  check bar-click-1 "desktop $(index), want 1" test "$(index)" = 1

  # cmd + alt - s: a region, saved and copied
  rm -rf ~/Pictures/Screenshots
  osascript -e 'set the clipboard to "empty"' || true
  press s cmd,alt
  shot screenshot-crosshair
  "$desk" drag 200 200 500 400
  sleep 3
  files=$(find ~/Pictures/Screenshots -name '*.png' 2>/dev/null | wc -l)
  clipboard=$(osascript -e 'clipboard info' 2>&1)
  check screenshot "$files files, clipboard: $clipboard" test "$files" -eq 1
  check screenshot-clipboard "clipboard: $clipboard" grep -q PNGf <<<"$clipboard"
  cp ~/Pictures/Screenshots/*.png out/shots/ 2>/dev/null || true
  for _ in 1 2; do allow_prompt screenshot || break; done

  # cmd - d: Spotlight, through System Events, which macOS 27 asks about
  press d cmd
  sleep 1
  for _ in 1 2; do allow_prompt spotlight || break; done
  shot spotlight
  spotlight=$("$desk" windows Spotlight | tr '\n' ';')
  check spotlight "windows: $spotlight" test -n "$spotlight"
  press escape -

  # Sticky and sending to another display need what a runner lacks: the
  # scripting addition, and a second display
  yabai -m window --focus "$little"
  press s cmd,ctrl
  record "INFO sticky cmd + ctrl - s gave is-sticky $(window "$little" is-sticky)"
  press s cmd,ctrl
  press 0 cmd,alt
  record "INFO sticky cmd + alt - 0 gave is-sticky $(window "$little" is-sticky)"
  press 0 cmd,alt
  press period cmd,alt
  record "INFO display cmd + alt - period left window $little on display $(window "$little" display)"

  # cmd + alt - r: yabai starts again and runs yabairc, whose signal
  # replaces itself
  before=$(pgrep -x yabai)
  press r cmd,alt
  wait_for "[[ -n \$(pgrep -x yabai) && \$(pgrep -x yabai) != $before ]]"
  wait_for "yabai -m query --spaces >/dev/null"
  check reload "yabai $before->$(pgrep -x yabai)" test "$(pgrep -x yabai)" != "$before"
  signals=$(yabai -m signal --list | jq '[.[] | select(.label == "load-sa")] | length')
  check reload-signal "$signals signals labelled load-sa" test "$signals" = 1
  check reload-skhd "skhd $(pgrep -x skhd)" pgrep -x skhd
  ;;
session)
  # cmd + alt - q: the log out dialog, cancelled with escape
  press q cmd,alt
  sleep 2
  shot logout
  dialog=$("$desk" windows loginwindow | tr '\n' ';')
  check logout-dialog "loginwindow: $dialog" test -n "$dialog"
  press escape -
  sleep 2
  record "INFO logout-cancel loginwindow after escape: $("$desk" windows loginwindow | tr '\n' ';')"
  shot logout-cancelled
  # cmd + alt - l: lock the screen, through System Events as well
  press l cmd,alt
  sleep 1
  for _ in 1 2; do allow_prompt lock || break; done
  wait_for "\"\$desk\" locked | grep -q locked=1"
  check lock "$("$desk" locked)" sh -c "\"$desk\" locked | grep -q locked=1"
  shot locked
  ;;
*)
  echo "unknown command $command"
  exit 2
  ;;
esac
