#!/usr/bin/env bash
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Drives an interactive zsh with direnv's asynchronous hook inside tmux and
# checks what the screen shows.
#
#   zsh-async.sh DIRENV ZSH OUTDIR
#
# Every check runs in a subshell of its own and records PASS or FAIL in
# OUTDIR/results.txt; observations that are not assertions are recorded as
# OBS.  A pane capture follows every step.  The script exits 1 if any check
# failed.  It sticks to bash 3.2, which is /bin/bash on Darwin.
set -u

direnv_bin=$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")
zsh_bin=$2
mkdir -p "$3"
out=$(cd "$3" && pwd -P)
root=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/zsh-async.XXXXXX")" && pwd -P)
home=$root/home
cfg=$home/.config/direnv
cache=$home/.cache
mkdir -p "$home" "$root/bin" "$cfg" "$cache"
ln -s "$direnv_bin" "$root/bin/direnv"
results=$out/results.txt
: > "$results"
echo 0 > "$root/n"
tgt=t
exec > >(tee -a "$out/log.txt") 2>&1
# TRACE=FILE writes an xtrace there, which needs BASH_XTRACEFD from bash 4.1
if [ -n "${TRACE:-}" ] && [ "${BASH_VERSINFO[0]}" -ge 5 ]; then
  exec 9> "$TRACE"
  BASH_XTRACEFD=9
  set -x
fi

# bash, which direnv runs, and coreutils may live outside /bin, as on NixOS
base_path=$root/bin:$(dirname "$(command -v bash)"):$(dirname "$(command -v sleep)"):/usr/bin:/bin:/usr/sbin:/sbin
shell_env() {
  printf '%s\n' env -i "HOME=$home" "USER=${USER:-runner}" "LOGNAME=${USER:-runner}" \
    "TERM=screen" "PATH=$base_path" "SHELL=$zsh_bin" \
    "XDG_CONFIG_HOME=$home/.config" "XDG_DATA_HOME=$home/.local/share" \
    "XDG_CACHE_HOME=$cache" "TMPDIR=$root"
}
# shellcheck disable=SC2207
envv=($(shell_env))

{
  echo "zsh: $zsh_bin $("$zsh_bin" --version)"
  echo "tmux: $(tmux -V)"
  echo "direnv: $direnv_bin $("$direnv_bin" version)"
  echo "uname: $(uname -a)"
} | tee "$out/versions.txt"

toml() {
  # toml on|off TIMEOUT, or toml none
  case $1 in
    none) rm -f "$cfg/direnv.toml" ;;
    on) printf '[global]\nasync = true\nasync_timeout = "%s"\n' "$2" > "$cfg/direnv.toml" ;;
    off) printf '[global]\nasync = false\n' > "$cfg/direnv.toml" ;;
  esac
}
toml on 300ms

mkdir -p "$home/proj/sub" "$home/other" "$home/quick"
printf 'sleep 6; export SLOW=done\n' > "$home/proj/.envrc"
printf 'sleep 6; export OTHER=1\n' > "$home/other/.envrc"
printf 'sleep 0.4; export QUICK=1\n' > "$home/quick/.envrc"
for d in proj other quick; do
  "${envv[@]}" direnv allow "$home/$d"
done

# Prompt with % escapes and prompt_subst, a right prompt, and a USR2 trap for
# the check that the hook leaves traps alone.  PATH is set again because a
# system /etc/zshenv, such as that of NixOS, may reset it and set
# DIRENV_CONFIG.
printf "export PATH='%s'\nunset DIRENV_CONFIG\n" "$base_path" > "$home/.zshrc"
cat >> "$home/.zshrc" <<'EOF'
setopt prompt_subst
PS1='[%?] ${SLOW:-unset} %1~ %# '
RPROMPT='[r]'
trap 'print -r -- got-usr2' USR2
eval "$(direnv hook zsh)"
EOF

# Same, with async-wait replaced by a command that fails at once, and a
# wrapper that counts how often the ready widget runs
mkdir -p "$root/zdot-noloop"
printf "export PATH='%s'\nunset DIRENV_CONFIG\n" "$base_path" > "$root/zdot-noloop/.zshrc"
cat >> "$root/zdot-noloop/.zshrc" <<'EOF'
setopt prompt_subst
PS1='[%?] ${SLOW:-unset} %1~ %# '
eval "$(direnv hook zsh | sed 's/ async-wait 2>/ async-wait-missing 2>/')"
functions[_t_ready]=$functions[_direnv_async_ready]
_direnv_async_ready() { print -r -- x >> ~/ready.count; _t_ready "$@"; }
EOF

printf 'set -g remain-on-exit on\nset -g status off\nset -g default-terminal screen\nset -g history-limit 5000\n' > "$root/tmux.conf"
sock=zsh-async-$$
tm() { tmux -L "$sock" -f "$root/tmux.conf" "$@"; }

start_session() {
  # start_session NAME ZDOTDIR [DIR]
  tm new-session -d -x 120 -y 40 -s "$1" -c "${3:-$home}" -- \
    "${envv[@]}" "ZDOTDIR=$2" "$zsh_bin" -d -i
}

scr() { tm capture-pane -p -t "$tgt"; }
snap() {
  local n
  n=$(($(cat "$root/n") + 1))
  echo "$n" > "$root/n"
  scr > "$out/$(printf %03d "$n")-${check:-setup}-$1.txt"
}
now() { perl -MTime::HiRes=time -e 'printf "%.2f", time'; }
le() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a <= b) }'; }
sub() { awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", a - b }'; }

# Screen lines with the right prompt and trailing blank lines removed
lines() {
  scr | sed -e 's/  *\[r\]$//' -e 's/ *$//' |
    awk '{ l[NR] = $0 } NF { last = NR } END { for (i = 1; i <= last; i++) print l[i] }'
}
last() { lines | tail -n 1; }

fail() {
  echo "FAIL $check: $*" | tee -a "$results"
  snap fail
  exit 1
}
obs() { echo "OBS $check: $*" | tee -a "$results"; }

# poll TENTHS COMMAND... runs COMMAND until it succeeds or TENTHS tenths of a
# second of wall-clock time have passed
poll() {
  local end
  end=$(awk -v t="$(now)" -v d="$1" 'BEGIN { printf "%.2f", t + d / 10 }')
  shift
  while :; do
    "$@" && return 0
    le "$(now)" "$end" || return 1
    sleep 0.1
  done
}
screen_has() { lines | grep -Eq -- "$1"; }
last_is() { last | grep -Eq -- "$1"; }
# wait_for TENTHS ERE waits until a screen line matches
wait_for() { poll "$1" screen_has "$2"; }
# wait_last TENTHS ERE waits until the last screen line matches
wait_last() { poll "$1" last_is "$2"; }
keys() { tm send-keys -t "$tgt" -l -- "$1"; }
run() {
  keys "$1"
  tm send-keys -t "$tgt" Enter
}
has_line() { lines | grep -Fxq -- "$1"; }
# tail_is LINE... checks that the screen ends with exactly these lines
tail_is() {
  local want got
  want=$(printf '%s\n' "$@")
  got=$(lines | tail -n $#)
  [ "$got" = "$want" ] || {
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got"
    return 1
  }
}

L='(direnv: loading) '
LRE='\(direnv: loading\) '
pre() { printf '^%s\\[%s\\] %s %s %%$' "${1:-}" "$2" "$3" "$4"; }
prompt() { printf '%s[%s] %s %s %%' "${1:-}" "$2" "$3" "$4"; }

# Brings the pane back to an idle prompt in / with nothing loaded, also after
# a check that failed half-way
reset_pane() {
  tm send-keys -t "$tgt" C-c
  sleep 0.3
  run 'unset DIRENV_LOADING_PROMPT DIRENV_LOG_FORMAT; cd /'
  wait_last 100 "$(pre '' '[0-9]+' unset /)" || fail "reset: no idle prompt in /"
  sleep 0.3
  tm send-keys -t "$tgt" C-l
  wait_last 20 "$(pre '' '[0-9]+' unset /)" || fail "reset: no prompt after C-l"
  [ "$(lines | wc -l | tr -d ' ')" -eq 1 ] || fail "reset: screen not clear"
  run 'true'
  wait_last 20 "$(pre '' 0 unset /)" || fail "reset: status not 0"
  tm send-keys -t "$tgt" C-l
  sleep 0.3
}

asyncdir_empty() {
  [ -z "$(ls -A "$cache/direnv/async" 2>/dev/null)" ]
}
# Workers and waiters of this direnv binary only, as other direnv processes
# may run on the same machine
procs() { pgrep -fl "$direnv_bin async-$1"; }
no_procs() {
  ! procs "$1" > /dev/null || { procs "$1"; return 1; }
}

c_load() {
  local t0 t1
  t0=$(now)
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "1: no loading prompt within 2 s"
  t1=$(now)
  snap cd
  le "$(sub "$t1" "$t0")" 1.5 || fail "1: prompt took $(sub "$t1" "$t0") s"
  has_line 'direnv: loading ~/proj/.envrc in the background' || fail "1: no background message"
  run 'ls'
  wait_last 15 "$(pre "$LRE" 0 unset proj)" && has_line sub || fail "2: ls"
  snap ls
  run 'cd sub'
  wait_last 15 "$(pre "$LRE" 0 unset sub)" || fail "2: cd sub"
  snap cd-sub
  run 'cd ..'
  wait_last 15 "$(pre "$LRE" 0 unset proj)" || fail "2: cd .."
  snap cd-up
  run 'echo "SLOW=${SLOW:-unset}"'
  wait_for 15 '^SLOW=unset$' && wait_last 15 "$(pre "$LRE" 0 unset proj)" || fail "2: echo"
  t1=$(now)
  snap echo
  le "$(sub "$t1" "$t0")" 4.5 || fail "2: commands took $(sub "$t1" "$t0") s"
  wait_for 100 '^direnv: export \+SLOW$' || fail "3: load did not finish"
  t1=$(now)
  sleep 0.5
  snap finished
  echo "load finished $(sub "$t1" "$t0") s after cd"
  tail_is "$(prompt "$L" 0 unset proj)" 'direnv: loading ~/proj/.envrc' \
    'direnv: export +SLOW' "$(prompt '' 0 done proj)" || fail "3: screen after the load"
  [ "$(scr | awk 'NF { l = $0 } END { print l }' | grep -o '\[r\]' | wc -l | tr -d ' ')" -eq 1 ] ||
    fail "3: right prompt not on the new prompt line once"
  run 'echo "SLOW=$SLOW"'
  wait_for 15 '^SLOW=done$' || fail "3: SLOW not done"
  run 'print -r -- "L=${DIRENV_LOADING-unset} PS1<$PS1>"'
  wait_for 15 '^L=unset PS1<\[%\?\] \$\{SLOW:-unset\} %1~ %# >$' || fail "3: PS1 or DIRENV_LOADING"
  snap after
}

c_typed() {
  local want x y
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  keys 'echo typed'
  wait_last 10 "$(pre "$LRE" 0 unset proj | sed 's/\$$//') echo typed$" || fail "typed text not shown"
  snap typed
  wait_for 100 '^direnv: export \+SLOW$' || fail "load did not finish"
  sleep 0.5
  snap finished
  want="$(prompt '' 0 done proj) echo typed"
  tail_is "$(prompt "$L" 0 unset proj) echo typed" 'direnv: loading ~/proj/.envrc' \
    'direnv: export +SLOW' "$want" || fail "screen after the load"
  x=$(tm display -p -t "$tgt" '#{cursor_x}')
  y=$(tm display -p -t "$tgt" '#{cursor_y}')
  [ "$x" -eq "${#want}" ] && [ "$y" -eq $(($(lines | wc -l) - 1)) ] ||
    fail "cursor at $x,$y, want ${#want},$(($(lines | wc -l) - 1))"
  tm send-keys -t "$tgt" Enter
  wait_for 15 '^typed$' && wait_last 15 "$(pre '' 0 done proj)" || fail "Enter did not run it"
  snap enter
}

c_cancel() {
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt for proj"
  run 'cd ~/other'
  wait_last 20 "$(pre "$LRE" 0 unset other)" || fail "no loading prompt for other"
  has_line 'direnv: loading ~/other/.envrc in the background' || fail "no message for other"
  snap other
  run 'cd /'
  wait_last 20 "$(pre '' 0 unset /)" || fail "prefix stayed after cd /"
  snap root
  sleep 1
  no_procs load || fail "async-load still runs"
  no_procs wait || fail "async-wait still runs"
  asyncdir_empty || { ls -la "$cache/direnv/async"; fail "job directory left"; }
  sleep 6.5
  snap later
  ! lines | grep -q '^direnv: export' || fail "late export message"
  ! lines | grep -Eq '^direnv: loading ~/(proj|other)/\.envrc$' || fail "late replay"
  wait_last 5 "$(pre '' 0 unset /)" || fail "prompt changed later"
  run 'echo "SLOW=${SLOW:-unset} OTHER=${OTHER:-unset}"'
  wait_for 15 '^SLOW=unset OTHER=unset$' || fail "env leaked"
  snap after
}

c_reload() {
  run 'cd ~/proj'
  wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' 0 done proj)" || fail "first load"
  tm send-keys -t "$tgt" C-l
  sleep 0.3
  run 'sleep 1; touch .envrc'
  wait_last 30 "$(pre "$LRE" 0 done proj)" || fail "no prefix during reload"
  has_line 'direnv: loading ~/proj/.envrc in the background' || fail "no background message"
  snap reloading
  run 'echo "SLOW=$SLOW"'
  wait_for 15 '^SLOW=done$' && wait_last 15 "$(pre "$LRE" 0 done proj)" || fail "SLOW lost while reloading"
  snap echo
  wait_for 100 '^direnv: export \+SLOW$' || fail "reload did not finish"
  sleep 0.5
  snap finished
  tail_is "$(prompt "$L" 0 done proj)" 'direnv: loading ~/proj/.envrc' \
    'direnv: export +SLOW' "$(prompt '' 0 done proj)" || fail "screen after the reload"
}

c_ctrlc() {
  local t0 t1
  toml on 5s
  run 'cd ~/proj'
  sleep 1
  snap waiting
  t0=$(now)
  tm send-keys -t "$tgt" C-c
  wait_last 15 "$(pre "$LRE" '[0-9]+' unset proj)" || fail "no loading prompt within 1.5 s of C-c"
  t1=$(now)
  snap interrupted
  echo "prompt $(sub "$t1" "$t0") s after C-c"
  # The terminal echoes ^C in front of the message
  screen_has 'direnv: loading ~/proj/\.envrc in the background$' || fail "no background message"
  wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' '[0-9]+' done proj)" ||
    fail "load did not complete"
  snap finished
  sleep 1
  no_procs load || fail "async-load still runs"
  asyncdir_empty || { ls -la "$cache/direnv/async"; fail "job directory left"; }
}

# A yank-pop right after the redraw still cycles through the kill ring, which
# fails if the redraw counts as the last widget
c_yank() {
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  keys alpha
  tm send-keys -t "$tgt" C-u
  keys beta
  tm send-keys -t "$tgt" C-u
  tm send-keys -t "$tgt" C-y
  wait_last 10 "$(pre "$LRE" 0 unset proj | sed 's/\$$//') beta$" || fail "yank"
  wait_for 100 '^direnv: export \+SLOW$' || fail "load did not finish"
  sleep 0.3
  snap finished
  tm send-keys -t "$tgt" M-y
  wait_last 10 "$(pre '' 0 done proj | sed 's/\$$//') alpha$" || fail "yank-pop after the redraw: $(last)"
  snap yank-pop
  tm send-keys -t "$tgt" C-u
}

# Ctrl-C in the wait window still aborts the rest of the command line, as
# it does without asynchronous loading, but keeps the background load
c_ctrlc_list() {
  local t0 t1
  toml on 5s
  run 'cd ~/proj && print -r -- list-ran'
  sleep 1
  t0=$(now)
  tm send-keys -t "$tgt" C-c
  wait_last 15 "$(pre "$LRE" '[0-9]+' unset proj)" || fail "no loading prompt within 1.5 s of C-c"
  t1=$(now)
  snap interrupted
  echo "prompt $(sub "$t1" "$t0") s after C-c"
  ! has_line list-ran || fail "the command line went on after C-c"
  wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' '[0-9]+' done proj)" ||
    fail "load did not complete"
  snap finished
  ! has_line list-ran || fail "the command line went on after C-c"
  sleep 1
  no_procs load || fail "async-load still runs"
  asyncdir_empty || { ls -la "$cache/direnv/async"; fail "job directory left"; }
}

c_prompt_var() {
  local setup want
  for v in empty empty-exported wait escape; do
    case $v in
      empty) setup='DIRENV_LOADING_PROMPT=' want='' ;;
      empty-exported) setup='export DIRENV_LOADING_PROMPT=' want='' ;;
      wait) setup="DIRENV_LOADING_PROMPT='[wait] '" want='\[wait\] ' ;;
      escape) setup="DIRENV_LOADING_PROMPT='%B[w]%b '" want='\[w\] ' ;;
    esac
    run "$setup"
    run 'cd ~/proj'
    wait_for 20 '^direnv: loading ~/proj/.envrc in the background$' &&
      wait_last 20 "$(pre "$want" 0 unset proj)" || fail "$v: prompt while loading"
    snap "$v-loading"
    if [ "$v" = escape ]; then
      wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' 0 done proj)" || fail "$v: load"
      snap "$v-finished"
    fi
    run 'cd /'
    wait_last 20 "$(pre '' 0 unset /)" || fail "$v: prompt after cd /"
    run 'print -r -- "PS1<$PS1>"'
    wait_for 15 '^PS1<\[%\?\] \$\{SLOW:-unset\} %1~ %# >$' || fail "$v: PS1 not restored"
    run 'unset DIRENV_LOADING_PROMPT'
    tm send-keys -t "$tgt" C-l
    sleep 0.3
  done
}

c_sync() {
  local t0 t1
  for v in off none; do
    toml "$v"
    t0=$(now)
    run 'cd ~/proj'
    sleep 2
    snap "$v-blocked"
    has_line "$(prompt '' 0 unset /) cd ~/proj" && [ "$(lines | grep -c ' %$')" -eq 0 ] ||
      fail "$v: prompt came back during the load"
    wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' 0 done proj)" || fail "$v: load"
    t1=$(now)
    snap "$v-finished"
    le 5.5 "$(sub "$t1" "$t0")" || fail "$v: load took only $(sub "$t1" "$t0") s"
    ! lines | grep -Eq 'in the background|direnv: loading\)' || fail "$v: async output"
    run 'print -r -- "L=${DIRENV_LOADING-unset}"'
    wait_for 15 '^L=unset$' || fail "$v: DIRENV_LOADING set"
    run 'cd /'
    wait_last 20 "$(pre '' 0 unset /)" || fail "$v: cd /"
    tm send-keys -t "$tgt" C-l
    sleep 0.3
  done
}

c_status() {
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  run 'false'
  wait_last 15 "$(pre "$LRE" 1 unset proj)" || fail "status not shown while loading"
  wait_for 100 '^direnv: export \+SLOW$' || fail "load did not finish"
  sleep 0.5
  snap finished
  [ "$(last)" = "$(prompt '' 1 done proj)" ] || fail "status lost in the redraw: $(last)"
  run 'print -r -- "PS1<$PS1>"'
  wait_for 15 '^PS1<\[%\?\] \$\{SLOW:-unset\} %1~ %# >$' || fail "PS1 not restored"
}

c_opts() {
  run 'setopt > ~/opts.before; trap > ~/traps.before'
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' 0 done proj)" || fail "load"
  run 'setopt > ~/opts.after; trap > ~/traps.after; kill -USR2 $$'
  wait_for 15 '^got-usr2$' || fail "USR2 trap lost"
  cp "$home"/opts.* "$home"/traps.* "$out/"
  cmp "$home/opts.before" "$home/opts.after" || { diff "$home/opts.before" "$home/opts.after"; fail "options changed"; }
  cmp "$home/traps.before" "$home/traps.after" || { diff "$home/traps.before" "$home/traps.after"; fail "traps changed"; }
  [ -s "$home/traps.before" ] || fail "trap list empty"
}

c_quick() {
  local t0 t1
  t0=$(now)
  run 'cd ~/quick'
  wait_for 30 '^direnv: export \+QUICK$' && wait_last 20 "$(pre '' 0 unset quick)" || fail "quick load not applied without Enter"
  t1=$(now)
  sleep 0.5
  snap finished
  echo "applied $(sub "$t1" "$t0") s after cd"
  run 'echo "QUICK=${QUICK-unset}"'
  wait_for 15 '^QUICK=1$' || fail "QUICK not set"
}

c_fgcmd() {
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  run 'sleep 8'
  wait_last 120 "$(pre '' 0 done proj)" || fail "no prompt after sleep"
  sleep 0.5
  snap after-sleep
  tail_is "$(prompt "$L" 0 unset proj) sleep 8" 'direnv: loading ~/proj/.envrc' \
    'direnv: export +SLOW' "$(prompt '' 0 done proj)" || fail "screen after sleep"
  local before
  before=$(lines)
  sleep 2
  [ "$(lines)" = "$before" ] || fail "screen changed later"
}

c_ctrlc_prompt() {
  local zpid
  zpid=$(tm display -p -t "$tgt" '#{pane_pid}')
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  ps -A -o pid,pgid,ppid,tpgid,stat,command | awk -v p="$zpid" 'NR == 1 || $1 == p || $3 == p' | tee "$out/ctrlc-prompt-ps.txt"
  keys 'echo discard'
  sleep 0.3
  tm send-keys -t "$tgt" C-c
  wait_last 15 "$(pre "$LRE" '[0-9]+' unset proj)" || fail "no new prompt after C-c"
  snap after-ctrlc
  ps -A -o pid,pgid,ppid,tpgid,stat,command | awk -v p="$zpid" 'NR == 1 || $1 == p || $3 == p' | tee -a "$out/ctrlc-prompt-ps.txt"
  wait_for 100 '^direnv: export \+SLOW$' || fail "no redraw after C-c at the prompt"
  wait_last 20 "$(pre '' '[0-9]+' done proj)" || fail "prompt after the load"
  snap finished
}

c_noloop() {
  local zpid count
  tgt=l
  rm -f "$home/ready.count"
  start_session l "$root/zdot-noloop"
  wait_last 50 "$(pre '' 0 unset '~')" || fail "noloop shell did not start"
  zpid=$(tm display -p -t l '#{pane_pid}')
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  sleep 3
  snap waiting
  count=$(wc -l < "$home/ready.count" 2> /dev/null | tr -d ' ')
  echo "ready widget ran ${count:-0} times; cpu $(ps -o time= -p "$zpid")"
  [ "${count:-0}" -eq 1 ] || fail "ready widget ran ${count:-0} times"
  sleep 4.5
  snap after-load
  count=$(wc -l < "$home/ready.count" | tr -d ' ')
  [ "$count" -eq 1 ] || fail "ready widget ran $count times"
  if last | grep -Eq "$(pre "$LRE" 0 unset proj)"; then
    obs "with a waiter that exits at once, the prefix stays until the next prompt"
  fi
  tm send-keys -t l Enter
  wait_last 20 "$(pre '' 0 done proj)" || fail "Enter did not apply the load"
  snap enter
  tm kill-session -t l
}

c_noninteractive() {
  local o e
  # The hook comes from the binary under test even if a system /etc/zshenv
  # resets PATH
  cd "$home" || fail "cd"
  o=$("${envv[@]}" "T_DIRENV=$direnv_bin" "$zsh_bin" -f -c 'unset DIRENV_CONFIG; eval "$($T_DIRENV hook zsh)"; cd ~/proj; print -r -- "SLOW=${SLOW-unset} L=${DIRENV_LOADING-unset}"' 2> "$out/nonint-c.err")
  echo "zsh -c: $o"
  [ "$o" = 'SLOW=unset L=unset' ] || fail "zsh -c: $o"
  [ ! -s "$out/nonint-c.err" ] || { cat "$out/nonint-c.err"; fail "zsh -c printed to stderr"; }
  printf '%s\n' 'unset DIRENV_CONFIG' 'eval "$($T_DIRENV hook zsh)"' 'cd ~/proj' 'print -r -- "SLOW=${SLOW-unset} L=${DIRENV_LOADING-unset}"' > "$root/script.zsh"
  o=$("${envv[@]}" "T_DIRENV=$direnv_bin" "$zsh_bin" -f "$root/script.zsh" 2> "$out/nonint-script.err")
  echo "zsh script: $o"
  [ "$o" = 'SLOW=unset L=unset' ] || fail "zsh script: $o"
  [ ! -s "$out/nonint-script.err" ] || { cat "$out/nonint-script.err"; fail "zsh script printed to stderr"; }
  # Interactive without zle: stdin is not a terminal
  printf '%s\n' 'cd ~/proj' 'print -r -- "L=${DIRENV_LOADING:+set}"' 'sleep 7' 'print -r -- "SLOW=${SLOW-unset} L=${DIRENV_LOADING-unset}"' |
    "${envv[@]}" "ZDOTDIR=$home" "$zsh_bin" -d -i > "$out/nozle.out" 2> "$out/nozle.err"
  echo "exit $?"
  cat "$out/nozle.out"
  cat "$out/nozle.err"
  grep -Fxq 'L=set' "$out/nozle.out" || fail "no zle: no background load"
  grep -Fxq 'SLOW=done L=unset' "$out/nozle.out" || fail "no zle: load not applied"
  ! grep -Eiq 'zle|error|not found|bad|can.t' "$out/nozle.err" || fail "no zle: errors on stderr"
}

c_subshell() {
  run '(cd ~/proj; print -r -- "sub=${SLOW-unset} L=${DIRENV_LOADING-unset}")'
  wait_for 15 '^sub=unset L=unset$' || fail "subshell"
  run 'print -r -- "cs=$(cd ~/other; print -r -- ${OTHER-unset})"'
  wait_for 15 '^cs=unset$' || fail "command substitution"
  sleep 1
  snap done
  ! lines | grep -q '^direnv:' || fail "direnv printed in a subshell"
  no_procs load || fail "a subshell started a load"
}

c_quiet() {
  run 'export DIRENV_LOG_FORMAT='
  tm send-keys -t "$tgt" C-l
  sleep 0.3
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  snap loading
  wait_last 100 "$(pre '' 0 done proj)" || fail "no redraw without messages"
  sleep 0.5
  snap finished
  lines > "$out/quiet-screen.txt"
  if [ "$(lines | grep -c ' %$')" -ne 1 ]; then
    obs "with DIRENV_LOG_FORMAT empty, $(lines | grep -c ' %$') prompt lines remain: $(lines | tr '\n' '|')"
  fi
  [ "$(lines | wc -l | tr -d ' ')" -le 2 ] || fail "unexpected lines"
  run 'unset DIRENV_LOG_FORMAT'
}

c_nested() {
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  run "$zsh_bin -d -i"
  wait_last 30 "$(pre "$LRE" 0 unset proj)" || fail "nested shell prompt"
  snap nested
  wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' 0 done proj)" || fail "nested shell did not apply"
  snap nested-finished
  tm send-keys -t "$tgt" C-l
  sleep 0.3
  run 'exit'
  sleep 1.5
  snap outer
  if has_line 'direnv: loading ~/proj/.envrc in the background'; then
    obs "after a nested shell claimed the job, the outer shell starts the load again"
  fi
  wait_for 100 '^direnv: export \+SLOW$' && wait_last 20 "$(pre '' '[0-9]+' done proj)" || fail "outer shell did not finish"
  snap outer-finished
}

c_ps2() {
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  run 'for x in 1 2; do'
  wait_last 10 '^for>$' || fail "no PS2"
  wait_for 100 '^direnv: export \+SLOW$' || fail "load did not finish"
  sleep 0.5
  snap finished
  obs "PS2 after the redraw: <$(last)>"
  run 'echo x$x; done'
  wait_for 20 '^x2$' || fail "loop did not run"
  snap done
}

c_isearch() {
  run 'echo isearch-target'
  run 'cd ~/proj'
  wait_last 20 "$(pre "$LRE" 0 unset proj)" || fail "no loading prompt"
  tm send-keys -t "$tgt" C-r
  keys 'isearch-t'
  sleep 0.5
  snap searching
  wait_for 100 '^direnv: export \+SLOW$' || fail "load did not finish"
  sleep 0.5
  snap finished
  obs "isearch after the redraw: <$(lines | tail -n 2 | tr '\n' '|')>"
  tm send-keys -t "$tgt" C-g
  sleep 0.5
  snap aborted
}

fd_list() {
  local zpid
  zpid=$(tm display -p -t t '#{pane_pid}')
  if [ -d "/proc/$zpid/fd" ]; then
    ls -l "/proc/$zpid/fd" | awk 'NR > 1 { print $9, $10, $11 }'
  else
    lsof -a -p "$zpid" -d 0-255 -F fn | grep -v '^p' | paste - -
  fi
}

c_fds() {
  fd_list > "$out/fds-$1.txt"
  cat "$out/fds-$1.txt"
  if [ "$1" = end ]; then
    [ "$(wc -l < "$out/fds-start.txt")" -eq "$(wc -l < "$out/fds-end.txt")" ] ||
      fail "open fds changed from $(wc -l < "$out/fds-start.txt") to $(wc -l < "$out/fds-end.txt")"
  fi
}
c_fds_start() { c_fds start; }
c_fds_end() { c_fds end; }

run_check() {
  check=$1
  echo "=== $check $(date -u +%T)"
  tgt=t
  if (
    case $check in
      noninteractive | noloop) ;;
      *) reset_pane ;;
    esac
    "c_$check"
  ); then
    echo "PASS $check" | tee -a "$results"
  else
    grep -q "^FAIL $check:" "$results" || echo "FAIL $check: exited" | tee -a "$results"
  fi
  tm kill-session -t l 2> /dev/null
  tm send-keys -t t C-c 2> /dev/null
  toml on 300ms
  check=
}

start_session t "$home"
wait_last 50 "$(pre '' 0 unset '~')" || { snap start; echo "zsh did not start"; exit 1; }
run 'print -r -- "hook=${+functions[_direnv_async_watch]} ${ZSH_VERSION}"'
wait_for 20 '^hook=1 ' || { snap start; echo "the async hook is not loaded"; exit 1; }
snap start

checks=${CHECKS:-fds_start load typed yank cancel reload ctrlc ctrlc_list prompt_var sync status opts quick fgcmd ctrlc_prompt noloop noninteractive subshell quiet nested ps2 isearch fds_end}
for c in $checks; do
  run_check "$c"
done
status=0
grep -q '^FAIL' "$results" && status=1
tm kill-server 2> /dev/null
pkill -f "$direnv_bin async-" 2> /dev/null
echo "--- results"
cat "$results"
exit "$status"
