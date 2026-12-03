#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Drives an interactive fish in tmux to test the fish hook of the
# asynchronous loading of direnv:
#
#   tests/fish-async.sh DIRENV OUT [CHECK...]
#
# DIRENV is the built direnv binary.  OUT receives one directory of pane
# captures per check, steps.log, and results.txt.  FISH names the fish binary
# (default: fish).  Every check runs in a fresh fish in a fresh tmux session,
# and every check runs even after another one failed.  The script exits 1 if
# any assertion failed.
set -uo pipefail

direnv_bin=$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")
mkdir -p "$2"
out=$(cd "$2" && pwd -P)
shift 2
fish_bin=$(command -v "${FISH:-fish}")
sock=fishasync$$
root=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/fishasync.XXXXXX")" && pwd -P)
failures=0
: > "$out/results.txt"
: > "$out/steps.log"

export HOME=$root/home
export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share
export XDG_CACHE_HOME=$HOME/.cache XDG_STATE_HOME=$HOME/.local/state
export PATH=$(dirname "$direnv_bin"):$PATH
unset DIRENV_DIR DIRENV_FILE DIRENV_DIFF DIRENV_WATCHES DIRENV_LOADING \
  DIRENV_LOADING_PROMPT DIRENV_CONFIG DIRENV_LOG_FORMAT DIRENV_DEBUG \
  direnv_fish_mode TMUX
mkdir -p "$XDG_CONFIG_HOME/direnv" "$XDG_CONFIG_HOME/fish" "$XDG_DATA_HOME" \
  "$XDG_CACHE_HOME" "$XDG_STATE_HOME" "$HOME/proj/sub" "$HOME/other"
printf 'sleep 6; export SLOW=done\n' > "$HOME/proj/.envrc"
printf 'sleep 6; export OTHER=1\n' > "$HOME/other/.envrc"
direnv allow "$HOME/proj"
direnv allow "$HOME/other"
printf '%s\n' 'set -g default-terminal screen' 'set -g history-limit 10000' \
  > "$root/tmux.conf"

T() { tmux -L "$sock" -f "$root/tmux.conf" "$@"; }

now_ms() {
  if [ -n "${EPOCHREALTIME:-}" ]; then
    local t=${EPOCHREALTIME/[.,]/}
    echo $((t / 1000))
  else
    perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'
  fi
}

log() { printf '%s %s: %s\n' "$(now_ms)" "${check:-setup}" "$*" >> "$out/steps.log"; }

ok() {
  printf 'PASS %s: %s\n' "$check" "$1" | tee -a "$out/results.txt"
}

bad() {
  printf 'FAIL %s: %s\n' "$check" "$1" | tee -a "$out/results.txt"
  failures=$((failures + 1))
}

# expect DESCRIPTION COMMAND... records whether COMMAND succeeds
expect() {
  local desc=$1
  shift
  if "$@"; then ok "$desc"; else bad "$desc"; return 1; fi
}

# Whole pane with its history, wrapped lines joined, trailing blanks dropped
screen() {
  T capture-pane -p -J -S - -t c | sed 's/[[:space:]]*$//' \
    | awk '{ l[NR] = $0 } END { e = NR; while (e > 0 && l[e] == "") e--; for (i = 1; i <= e; i++) print l[i] }'
}

cursor_line() {
  local y
  y=$(T display -p -t c '#{cursor_y}')
  T capture-pane -p -t c | sed -n "$((y + 1))p" | sed 's/[[:space:]]*$//'
}

snap() {
  n=$((n + 1))
  last_snap=$check_dir/$(printf %02d "$n")-$1.txt
  screen > "$last_snap"
  log "snap $(basename "$last_snap"), cursor line: $(cursor_line)"
}

keys() { log "keys $*"; T send-keys -t c "$@"; }
literal() { log "type $1"; T send-keys -t c -l -- "$1"; }

# wait_cursor REGEX SECONDS NAME waits until the cursor line matches REGEX
wait_cursor() {
  local deadline=$(($(now_ms) + $2 * 1000))
  while ! cursor_line | grep -Eq -- "$1"; do
    if [ "$(now_ms)" -ge "$deadline" ]; then
      snap "$3-timeout"
      log "timeout waiting for cursor line /$1/"
      return 1
    fi
    sleep 0.05
  done
  snap "$3"
}

# wait_screen REGEX SECONDS NAME waits until a line of the pane matches REGEX
wait_screen() {
  local deadline=$(($(now_ms) + $2 * 1000))
  while ! screen | grep -Eq -- "$1"; do
    if [ "$(now_ms)" -ge "$deadline" ]; then
      snap "$3-timeout"
      log "timeout waiting for a line /$1/"
      return 1
    fi
    sleep 0.05
  done
  snap "$3"
}

count_lines() { screen | grep -cF -- "$1"; }

# run COMMAND PROMPT_REGEX SECONDS NAME types COMMAND, presses Enter, and
# waits until fish shows the command and then a prompt that matches
# PROMPT_REGEX on the cursor line.  It sets run_ms to the time from Enter to
# that prompt.
run() {
  local cmd=$1 before deadline t0
  before=$(count_lines "> $cmd")
  literal "$cmd"
  deadline=$(($(now_ms) + 3000))
  until [ "$(count_lines "> $cmd")" -gt "$before" ]; do
    if [ "$(now_ms)" -ge "$deadline" ]; then
      snap "$4-notyped"
      bad "fish shows the typed command: $cmd"
      return 1
    fi
    sleep 0.05
  done
  t0=$(now_ms)
  keys Enter
  if wait_cursor "$2" "$3" "$4"; then
    run_ms=$(($(now_ms) - t0))
    log "prompt after $run_ms ms"
  else
    bad "prompt /$2/ within $3 s after: $cmd"
    return 1
  fi
}

# Lines after the last line that ends with "> COMMAND"
tail_after() {
  screen | awk -v c="> $1" '
    { l[NR] = $0; n = length($0); m = length(c)
      if (n >= m && substr($0, n - m + 1) == c) last = NR }
    END { for (i = last + 1; i <= NR; i++) print l[i] }'
}

# has_output COMMAND REGEX checks the output of the last COMMAND
has_output() { tail_after "$1" | sed '$d' | grep -Eq -- "$2"; }

# same_tail COMMAND EXPECTED compares the lines after COMMAND with EXPECTED
same_tail() {
  local got
  got=$(tail_after "$1")
  if [ "$got" = "$2" ]; then return 0; fi
  {
    echo "expected after '> $1':"
    printf '%s\n' "$2" | sed 's/^/  | /'
    echo "got:"
    printf '%s\n' "$got" | sed 's/^/  | /'
  } | tee -a "$check_dir/mismatch.txt"
  return 1
}

no_proc() { ! pgrep -f "$direnv_bin async-$1" > /dev/null; }
has_proc() { pgrep -f "$direnv_bin async-$1" > /dev/null; }
async_dir_empty() { [ -z "$(ls -A "$XDG_CACHE_HOME/direnv/async" 2> /dev/null)" ]; }

# Body of a function as `functions` prints it, without its "# Defined" line
same_function() {
  if diff <(grep -v '^# ' "$check_dir/$1") <(grep -v '^# ' "$check_dir/$2") \
    > "$check_dir/function.diff"; then
    return 0
  fi
  cat "$check_dir/function.diff"
  return 1
}

toml() { printf '[global]\n' > "$XDG_CONFIG_HOME/direnv/direnv.toml"; printf '%s\n' "$@" >> "$XDG_CONFIG_HOME/direnv/direnv.toml"; }

# write_config writes config.fish with a plain prompt, the lines on stdin,
# and the hook
write_config() {
  {
    echo "set -g fish_greeting ''"
    echo "set -g fish_autosuggestion_enabled 0"
    echo "function fish_prompt; printf '[%s|%s] %s> ' \$status (string join , \$pipestatus) (basename \$PWD); end"
    cat
    echo "direnv hook fish | source"
  } > "$XDG_CONFIG_HOME/fish/config.fish"
}

stop_session() {
  T kill-session -t c 2> /dev/null
  pkill -f "$direnv_bin async-" 2> /dev/null
  sleep 0.2
}

# start DIR PROMPT_REGEX starts fish in a new session
start() {
  check_dir=$out/$check
  mkdir -p "$check_dir"
  n=0
  stop_session
  # fish_vi_key_bindings and other functions set universal variables
  rm -rf "$XDG_CACHE_HOME/direnv/async" "$XDG_CONFIG_HOME/fish/fish_variables"
  cp "$XDG_CONFIG_HOME/fish/config.fish" "$check_dir/config.fish"
  cp "$XDG_CONFIG_HOME/direnv/direnv.toml" "$check_dir/direnv.toml" 2> /dev/null
  log "start fish in $1"
  T new-session -d -s c -x 120 -y 40 -c "$1" -e "OUT=$check_dir" "$fish_bin" -i
  fish_pid=$(T display -p -t c '#{pane_pid}')
  log "fish pid $fish_pid: $(ps -o comm= -p "$fish_pid")"
  if ! wait_cursor "$2" 15 start; then
    bad "fish starts with the prompt /$2/"
    return 1
  fi
}

P='\(direnv: loading\) '

check_basic() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'functions fish_mode_prompt > $OUT/fmp-before.txt; sleep 100 &' '^\[0\|0\] home>$' 5 setup || return
  run 'false' '^\[1\|1\] home>$' 5 false || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  expect "1: prompt with the prefix back $run_ms ms after Enter (limit 1500)" test "$run_ms" -lt 1500
  expect "1: background message" has_output 'cd ~/proj' '^direnv: loading ~/proj/.envrc in the background$'

  local wpid wppid wpgid fpgid
  wpid=$(pgrep -f "$direnv_bin async-wait" | head -n 1)
  if [ -n "$wpid" ]; then
    read -r wppid wpgid < <(ps -o ppid= -o pgid= -p "$wpid")
    fpgid=$(ps -o pgid= -p "$fish_pid" | tr -d ' ')
    echo "fish pid $fish_pid pgid $fpgid; waiter pid $wpid ppid $wppid pgid $wpgid" \
      | tee "$check_dir/waiter.txt"
    expect "waiter's parent is fish ($wppid = $fish_pid)" test "$wppid" = "$fish_pid"
    expect "waiter in a process group of its own ($wpgid, fish $fpgid)" test "$wpgid" != "$fpgid"
  else
    bad "waiter runs while loading"
  fi

  run 'ls' "^$P\\[0\\|0\\] proj>\$" 2 ls && expect "2: ls runs at once" has_output 'ls' '^sub/?$'
  run 'cd sub' "^$P\\[0\\|0\\] sub>\$" 2 cd-sub && ok "2: cd sub runs at once with the prefix"
  run 'cd ..' "^$P\\[0\\|0\\] proj>\$" 2 cd-up && ok "2: cd .. runs at once with the prefix"
  local c='echo SLOW=(set -q SLOW; and echo $SLOW; or echo unset)'
  run "$c" "^$P\\[0\\|0\\] proj>\$" 2 slow-unset && expect "2: SLOW unset while loading" has_output "$c" '^SLOW=unset$'
  run 'true | false' "^$P\\[1\\|0,1\\] proj>\$" 2 pipestatus && ok "10: status and pipestatus reach fish_prompt with the prefix"

  if wait_cursor '^\[1\|0,1\] proj>$' 15 redraw; then
    ok "3: prompt redrawn without the prefix and with the same status, without Enter"
    sleep 1
    snap settled
    expect "3: old prompt, the replayed messages on lines of their own, one new prompt" \
      same_tail 'true | false' "(direnv: loading) [1|0,1] proj>
direnv: loading ~/proj/.envrc
direnv: export +SLOW
[1|0,1] proj>"
  else
    bad "3: prompt redrawn without the prefix after the load"
  fi
  run 'echo SLOW=$SLOW' '^\[0\|0\] proj>$' 3 slow-done && expect "3: SLOW=done" has_output 'echo SLOW=$SLOW' '^SLOW=done$'
  c='functions fish_mode_prompt > $OUT/fmp-after.txt; status is-interactive-job-control; and echo JC=interactive; jobs'
  run "$c" '^\[0\|0\] proj>$' 3 after || return
  expect "10: fish_mode_prompt restored" same_function fmp-before.txt fmp-after.txt
  expect "job control mode restored" has_output "$c" '^JC=interactive$'
  expect "jobs lists the user's sleep 100 and nothing else" \
    eval 'tail_after "$c" | sed "\$d" | grep -v "^JC=" | grep -v "^Job" | awk "END { exit !(NR == 1 && /sleep 100 &\$/) }"'
  expect "no waiter or worker left" eval 'no_proc wait && no_proc load'
  expect "no job directory left" async_dir_empty
}

check_typed() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  literal 'echo typed'
  wait_cursor "^$P\\[0\\|0\\] proj> echo typed\$" 2 typed || { bad "4: typed text shown"; return; }
  keys Left Left Left
  if wait_cursor '^\[0\|0\] proj> echo typed$' 15 redraw; then
    ok "4: typed text survives the redraw"
    sleep 1
    snap settled
    expect "4: screen after the load" same_tail 'cd ~/proj' "direnv: loading ~/proj/.envrc in the background
(direnv: loading) [0|0] proj> echo typed
direnv: loading ~/proj/.envrc
direnv: export +SLOW
[0|0] proj> echo typed"
  else
    bad "4: prompt redrawn with the typed text"
    return
  fi
  literal 'X'
  wait_cursor '^\[0\|0\] proj> echo tyXped$' 2 cursor && ok "4: cursor position kept"
  keys Enter
  wait_cursor '^\[0\|0\] proj>$' 3 enter && expect "4: Enter runs the typed command" has_output 'echo tyXped' '^tyXped$'
}

check_ctrlc_prompt() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  literal 'echo abandoned'
  wait_cursor "proj> echo abandoned\$" 2 typed || return
  keys C-c
  sleep 0.5
  snap ctrl-c
  expect "waiter survives a Ctrl-C at the prompt" has_proc wait
  if wait_screen '^direnv: export \+SLOW$' 15 redraw; then
    ok "load applied without Enter after a Ctrl-C at the prompt"
  else
    bad "load applied without Enter after a Ctrl-C at the prompt"
    keys Enter
  fi
  run 'echo SLOW=$SLOW' '^\[0\|0\] proj>$' 15 slow-done && expect "SLOW=done" has_output 'echo SLOW=$SLOW' '^SLOW=done$'
}

check_busy() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  run 'sleep 8' '^\[0\|0\] proj>$' 12 sleep || return
  sleep 1
  snap settled
  expect "load that ends during a command is applied once after it" same_tail 'sleep 8' "direnv: loading ~/proj/.envrc
direnv: export +SLOW
[0|0] proj>"
}

check_multiline() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config <<'EOF'
function fish_prompt; printf 'L1 [%s]\n%s> ' $status (basename $PWD); end
EOF
  start "$HOME" '^home>$' || return
  run 'cd ~/proj' '^proj>$' 5 cd-proj || return
  literal 'echo typed'
  wait_cursor '^proj> echo typed$' 2 typed || return
  sleep 8
  snap settled
  expect "two-line prompt redrawn below the messages" same_tail 'cd ~/proj' "direnv: loading ~/proj/.envrc in the background
(direnv: loading) L1 [0]
proj> echo typed
direnv: loading ~/proj/.envrc
direnv: export +SLOW
L1 [0]
proj> echo typed"
}

check_cancel() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  run 'cd ~/other' "^$P\\[0\\|0\\] other>\$" 5 cd-other || return
  expect "5: other loads in the background" has_output 'cd ~/other' '^direnv: loading ~/other/.envrc in the background$'
  run 'cd /' '^\[0\|0\] />$' 5 cd-root && ok "5: no prefix after cd /"
  sleep 1
  expect "5: no worker a second later" no_proc load
  expect "5: no job directory" async_dir_empty
  sleep 7
  snap late
  expect "5: nothing printed after cd /" same_tail 'cd /' '[0|0] />'
  expect "5: no waiter left" no_proc wait
}

check_reload() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  wait_cursor '^\[0\|0\] proj>$' 15 loaded || { bad "6: first load"; return; }
  run 'sleep 1; touch .envrc' "^$P\\[0\\|0\\] proj>\$" 5 touch && ok "6: prefix while reloading"
  run 'echo SLOW=$SLOW' "^$P\\[0\\|0\\] proj>\$" 2 slow-kept && expect "6: SLOW stays done while reloading" has_output 'echo SLOW=$SLOW' '^SLOW=done$'
  if wait_cursor '^\[0\|0\] proj>$' 15 reloaded; then
    ok "6: reload ends and the prefix goes"
    expect "6: export message after the reload" has_output 'echo SLOW=$SLOW' '^direnv: export '
  else
    bad "6: reload ends"
  fi
}

check_ctrlc_wait() {
  toml 'async = true' 'async_timeout = "5s"'
  write_config < /dev/null
  start / '^\[0\|0\] />$' || return
  literal 'cd ~/proj'
  keys Enter
  sleep 1
  local t0=$(now_ms) dt
  keys C-c
  if wait_cursor "^$P\\[[0-9|,]+\\] proj>\$" 3 ctrl-c; then
    dt=$(($(now_ms) - t0))
    expect "7: prompt with the prefix $dt ms after Ctrl-C (limit 1000)" test "$dt" -lt 1000
  else
    bad "7: prompt with the prefix after Ctrl-C"
  fi
  local c='set -q DIRENV_LOADING; and echo LOADING=yes; status is-interactive-job-control; and echo JC=interactive'
  run "$c" '^.*proj>$' 3 state || return
  expect "7: DIRENV_LOADING set after Ctrl-C" has_output "$c" '^LOADING=yes$'
  expect "7: job control mode restored after Ctrl-C" has_output "$c" '^JC=interactive$'
  if wait_screen '^direnv: export \+SLOW$' 15 loaded; then
    ok "7: the load completes later"
  else
    bad "7: the load completes later"
    keys Enter
  fi
  run 'echo SLOW=$SLOW' '^\[0\|0\] proj>$' 15 slow-done && expect "7: SLOW=done" has_output 'echo SLOW=$SLOW' '^SLOW=done$'
  expect "7: one background load only" test "$(count_lines 'in the background')" -eq 1
  expect "7: no job directory left" async_dir_empty
}

check_ctrlc_sync() {
  toml 'async = false'
  write_config < /dev/null
  start / '^\[0\|0\] />$' || return
  literal 'cd ~/proj'
  keys Enter
  sleep 1
  keys C-c
  wait_cursor '^\[[0-9|,]+\] proj>$' 5 ctrl-c && ok "async = false: Ctrl-C gives up the load"
  local c='functions -q __direnv_sigint; and echo HANDLER=left; or echo HANDLER=gone; set -q SLOW; and echo SLOW=set'
  run "$c" '^\[[0-9|,]+\] proj>$' 15 state || return
  expect "async = false: no SIGINT handler left after Ctrl-C" has_output "$c" '^HANDLER=gone$'
  expect "async = false: Ctrl-C leaves SLOW unset" eval "! has_output '$c' '^SLOW=set$'"
}

check_prompt_var() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  local c='set -q DIRENV_LOADING; and echo LOADING=yes'
  run 'set -gx DIRENV_LOADING_PROMPT ""' '^\[0\|0\] home>$' 3 exported || return
  run 'cd ~/proj' '^\[0\|0\] proj>$' 5 cd-proj && ok "8: exported empty DIRENV_LOADING_PROMPT disables the prefix"
  run "$c" '^\[0\|0\] proj>$' 3 loading && expect "8: still loading without the prefix" has_output "$c" '^LOADING=yes$'
  run 'cd /' '^\[0\|0\] />$' 5 cd-root
  run 'set -e DIRENV_LOADING_PROMPT; set -g DIRENV_LOADING_PROMPT ""' '^\[0\|0\] />$' 3 global
  run 'cd ~/proj' '^\[0\|0\] proj>$' 5 cd-proj2 && ok "8: unexported empty DIRENV_LOADING_PROMPT disables the prefix"
  run "$c" '^\[0\|0\] proj>$' 3 loading2 && expect "8: still loading without the prefix (unexported)" has_output "$c" '^LOADING=yes$'
  run 'cd /' '^\[0\|0\] />$' 5 cd-root2
  run 'set -gx DIRENV_LOADING_PROMPT "[wait] "' '^\[0\|0\] />$' 3 wait
  run 'cd ~/proj' '^\[wait\] \[0\|0\] proj>$' 5 cd-proj3 && ok "8: DIRENV_LOADING_PROMPT='[wait] ' replaces the prefix"
  wait_cursor '^\[0\|0\] proj>$' 15 redraw && ok "8: custom prefix goes after the load"
}

check_sync() {
  toml 'async = false'
  write_config < /dev/null
  start "$HOME" '^\[0\|0\] home>$' || return
  if run 'cd ~/proj' '^\[0\|0\] proj>$' 12 cd-proj; then
    expect "9: async = false blocks for the whole load ($run_ms ms)" test "$run_ms" -ge 5500
    expect "9: export message" has_output 'cd ~/proj' '^direnv: export \+SLOW$'
  fi
  local c='set -q DIRENV_LOADING; and echo LOADING=yes; or echo LOADING=no'
  run "$c" '^\[0\|0\] proj>$' 3 state && expect "9: DIRENV_LOADING never set" has_output "$c" '^LOADING=no$'
  rm -f "$XDG_CONFIG_HOME/direnv/direnv.toml"
  run 'cd /' '^\[0\|0\] />$' 5 cd-root
  if run 'cd ~/other' '^\[0\|0\] other>$' 12 cd-other; then
    expect "9: no direnv.toml blocks for the whole load ($run_ms ms)" test "$run_ms" -ge 5500
  fi
  run "$c" '^\[0\|0\] other>$' 3 state2 && expect "9: DIRENV_LOADING never set without direnv.toml" has_output "$c" '^LOADING=no$'
  expect "9: never a prefix or a background message" eval '! screen | grep -Eq "^\(direnv: loading\)|in the background"'
}

check_vi() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config <<< 'fish_vi_key_bindings'
  start "$HOME" '^\[I\] \[0\|0\] home>$' || return
  run 'functions fish_mode_prompt > $OUT/fmp-before.txt' '^\[I\] \[0\|0\] home>$' 3 setup || return
  run 'cd ~/proj' "^$P\\[I\\] \\[0\\|0\\] proj>\$" 5 cd-proj && ok "vi: prefix before the mode indicator"
  keys Escape
  wait_cursor "^$P\\[N\\] \\[0\\|0\\] proj>\$" 3 normal && ok "vi: normal mode keeps the prefix"
  keys i
  wait_cursor "^$P\\[I\\] \\[0\\|0\\] proj>\$" 3 insert && ok "vi: insert mode keeps the prefix"
  if wait_cursor '^\[I\] \[0\|0\] proj>$' 15 redraw; then
    ok "vi: redraw without the prefix"
    sleep 1
    snap settled
    expect "vi: screen after the load" same_tail 'cd ~/proj' "direnv: loading ~/proj/.envrc in the background
(direnv: loading) [I] [0|0] proj>
direnv: loading ~/proj/.envrc
direnv: export +SLOW
[I] [0|0] proj>"
  else
    bad "vi: redraw without the prefix"
  fi
  run 'functions fish_mode_prompt > $OUT/fmp-after.txt' '^\[I\] \[0\|0\] proj>$' 3 after && \
    expect "vi: fish_mode_prompt restored" same_function fmp-before.txt fmp-after.txt
}

check_user_mode_prompt() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config <<'EOF'
function fish_mode_prompt; printf 'M%s ' $status; end
EOF
  start "$HOME" '^M0 \[0\|0\] home>$' || return
  run 'functions fish_mode_prompt > $OUT/fmp-before.txt' '^M0 \[0\|0\] home>$' 3 setup || return
  run 'false' '^M1 \[1\|1\] home>$' 3 false || return
  run 'cd ~/proj' "^${P}M0 \\[0\\|0\\] proj>\$" 5 cd-proj && ok "user fish_mode_prompt wrapped"
  run 'false' "^${P}M1 \\[1\\|1\\] proj>\$" 3 false2 && ok "user fish_mode_prompt sees the status through the wrapper"
  wait_cursor '^M[01] \[1\|1\] proj>$' 15 redraw && ok "user fish_mode_prompt back without the prefix"
  run 'functions fish_mode_prompt > $OUT/fmp-after.txt' '^M0 \[0\|0\] proj>$' 3 after && \
    expect "user fish_mode_prompt restored" same_function fmp-before.txt fmp-after.txt
}

check_no_mode_prompt() {
  toml 'async = true' 'async_timeout = "300ms"'
  write_config <<< 'functions -e fish_mode_prompt'
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj && ok "prefix without a fish_mode_prompt"
  wait_cursor '^\[0\|0\] proj>$' 15 redraw || { bad "redraw without a fish_mode_prompt"; return; }
  local c='functions -q fish_mode_prompt; and echo FMP=defined; or echo FMP=absent'
  run "$c" '^\[0\|0\] proj>$' 3 after && expect "erased fish_mode_prompt stays erased" has_output "$c" '^FMP=absent$'
}

# check_arrow MODE tests direnv_fish_mode MODE with prevd on alt-left
check_arrow() {
  toml 'async = true' 'async_timeout = "300ms"'
  if [ -n "$1" ]; then
    write_config <<< "set -g direnv_fish_mode $1"
  else
    write_config < /dev/null
  fi
  start "$HOME" '^\[0\|0\] home>$' || return
  run 'cd ~/proj' "^$P\\[0\\|0\\] proj>\$" 5 cd-proj || return
  run 'cd /' '^\[0\|0\] />$' 5 cd-root || return
  keys M-Left
  case $1 in
    '')
      wait_cursor "^$P\\[0\\|0\\] proj>\$" 3 arrow && ok "default: alt-left loads at once"
      expect "default: background message after alt-left" test "$(count_lines 'direnv: loading ~/proj/.envrc in the background')" -eq 2
      ;;
    eval_after_arrow)
      wait_cursor '^\[0\|0\] proj>$' 3 arrow && ok "eval_after_arrow: alt-left changes the directory"
      sleep 1
      snap arrow-wait
      expect "eval_after_arrow: no load before a command" test "$(count_lines 'in the background')" -eq 1
      run 'echo X' "^$P\\[0\\|0\\] proj>\$" 5 echo || return
      expect "eval_after_arrow: load starts before the command" same_tail 'echo X' "direnv: loading ~/proj/.envrc in the background

X
(direnv: loading) [0|0] proj>"
      ;;
    disable_arrow)
      wait_cursor '^\[0\|0\] proj>$' 3 arrow && ok "disable_arrow: alt-left changes the directory"
      sleep 1
      snap arrow-wait
      expect "disable_arrow: no load before a command" test "$(count_lines 'in the background')" -eq 1
      run 'echo X' "^$P\\[0\\|0\\] proj>\$" 5 echo || return
      expect "disable_arrow: load starts after the command" same_tail 'echo X' "X
direnv: loading ~/proj/.envrc in the background
(direnv: loading) [0|0] proj>"
      ;;
  esac
  if wait_screen '^direnv: export \+SLOW$' 15 redraw; then
    ok "${1:-default}: load applied without Enter"
    sleep 1
    snap settled
  else
    bad "${1:-default}: load applied without Enter"
    keys Enter
  fi
  run 'echo SLOW=$SLOW' '^\[0\|0\] proj>$' 15 slow-done && expect "${1:-default}: SLOW=done" has_output 'echo SLOW=$SLOW' '^SLOW=done$'
}

check_arrow_default() { check_arrow ''; }
check_arrow_eval_after() { check_arrow eval_after_arrow; }
check_arrow_disable() { check_arrow disable_arrow; }

all_checks=(basic typed ctrlc_prompt busy multiline cancel reload ctrlc_wait
  ctrlc_sync prompt_var sync vi user_mode_prompt no_mode_prompt arrow_default
  arrow_eval_after arrow_disable)

log "fish $("$fish_bin" --version), $(tmux -V), direnv $direnv_bin"
for check in "${@:-${all_checks[@]}}"; do
  log "begin"
  "check_$check"
  log "end"
done
stop_session
T kill-server 2> /dev/null

check=jobs
if grep -lE "Job [0-9]+, |has (ended|stopped)" "$out"/*/*.txt > "$out/job-messages.txt"; then
  bad "no job messages in any capture (see job-messages.txt)"
else
  ok "no job messages in any capture"
fi

echo "$failures failure(s)" | tee -a "$out/results.txt"
[ "$failures" -eq 0 ]
