#!/usr/bin/env bash
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Interactive test of the bash hook of direnv's asynchronous loading.  It
# drives an interactive bash inside tmux, saves a pane capture after every
# step, and keeps going after a failed check so that one run reports all of
# them.  It exits 1 if any check failed.
#
#   [SECTIONS="main ..."] bash-async-test.sh BASH DIRENV OUT
#
# BASH is the bash under test, DIRENV the direnv binary, and OUT the
# directory for captures, logs, results.txt, timings.txt, and diag.txt.
# SECTIONS picks the groups of checks to run; the list at the end of the
# script names them all.  The script itself needs bash 4 or later, tmux,
# perl, and pgrep.
set -uo pipefail

BASH_UT=$1
DIRENV=$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")
mkdir -p "$3"
OUT=$(cd "$3" && pwd -P)
T=$(cd "$(mktemp -d)" && pwd -P)
H=$T/home
export HOME=$H XDG_CONFIG_HOME=$H/.config XDG_DATA_HOME=$H/.local/share XDG_CACHE_HOME=$H/.cache
ASYNC=$XDG_CACHE_HOME/direnv/async
RESULTS=$OUT/results.txt
: > "$RESULTS"
FAILS=0
TM=(tmux -L "direnv-bash-$$" -f /dev/null)
BASH_MAJOR_MINOR=$("$BASH_UT" -c 'echo $((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1]))')

{
  echo "bash under test: $BASH_UT"
  "$BASH_UT" --version | head -n 1
  tmux -V
  "$DIRENV" version
  uname -a
} | tee "$OUT/versions.txt"

mkdir -p "$H/proj/sub" "$H/other" "$XDG_CONFIG_HOME/direnv" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
printf 'sleep 6; export SLOW=done\n' > "$H/proj/.envrc"
printf 'sleep 6; export OTHER=1\n' > "$H/other/.envrc"
"$DIRENV" allow "$H/proj"
"$DIRENV" allow "$H/other"

cat > "$T/shell.sh" << EOF
#!/bin/sh
exec env -i HOME='$H' PATH='$(dirname "$DIRENV"):$PATH' TERM=screen LANG=C \\
  XDG_CONFIG_HOME='$XDG_CONFIG_HOME' XDG_DATA_HOME='$XDG_DATA_HOME' \\
  XDG_CACHE_HOME='$XDG_CACHE_HOME' BASH_SILENCE_DEPRECATION_WARNING=1 \\
  T_OUT='$OUT' '$BASH_UT' --noprofile --norc -i
EOF
chmod +x "$T/shell.sh"

# Prompts of the main scenario, as capture-pane prints them without the
# trailing space
P_ANY='^(\(direnv: loading\) )?\[[0-9]+\] [^ ]+ \$$'
P_LOAD='^\(direnv: loading\) \[[0-9]+\] [^ ]+ \$$'
P_PLAIN='^\[[0-9]+\] [^ ]+ \$$'

config() {
  local f=$XDG_CONFIG_HOME/direnv/direnv.toml
  case $1 in
    none) rm -f "$f" ;;
    off) printf '[global]\nasync = false\n' > "$f" ;;
    *) printf '[global]\nasync = true\nasync_timeout = "%s"\n' "$1" > "$f" ;;
  esac
}

now() { perl -MTime::HiRes=time -e 'printf "%d\n", time * 1000'; }

log() { echo "$*" | tee -a "$RESULTS"; }
pass() { log "ok: [$S] $*"; }
fail() {
  log "FAIL: [$S] $*"
  FAILS=$((FAILS + 1))
}
# expect DESCRIPTION COMMAND...
expect() {
  if "${@:2}"; then pass "$1"; else fail "$1"; fi
}

# Absolute line of the cursor in the pane's history
abs() {
  set -- $("${TM[@]}" display -p -t "$S" '#{history_size} #{cursor_y}')
  echo $(($1 + $2))
}
# Line under the cursor, without trailing spaces
curline() {
  local y
  y=$("${TM[@]}" display -p -t "$S" '#{cursor_y}')
  "${TM[@]}" capture-pane -p -t "$S" -S "$y" -E "$y"
}
# Everything from absolute line $1 on
since() {
  "${TM[@]}" capture-pane -p -t "$S" -S - -E - | sed -n "$(($1 + 1)),\$p"
}
# Same with wrapped lines joined, which changes the line numbers, so it
# starts at the line relative to the visible pane
since_joined() {
  local hist
  hist=$("${TM[@]}" display -p -t "$S" '#{history_size}')
  "${TM[@]}" capture-pane -p -J -t "$S" -S "$(($1 - hist))" -E - | sed 's/ *$//'
}
N=0
save() {
  N=$((N + 1))
  "${TM[@]}" capture-pane -p -t "$S" -S - -E - > "$OUT/$(printf '%03d' "$N")-$S-$1.txt"
}

# wait_prompt AFTER REGEX SECONDS: waits until the cursor is on a line after
# AFTER that matches REGEX
wait_prompt() {
  local after=$1 re=$2 limit=$(($3 * 1000)) start line
  start=$(now)
  while :; do
    line=$(curline)
    if [ "$(abs)" -gt "$after" ] && [[ $line =~ $re ]]; then
      return 0
    fi
    [ $(($(now) - start)) -lt "$limit" ] || return 1
    sleep 0.1
  done
}

# start SESSION RCFILE [PROMPT]: starts bash without the system's rc files,
# which Debian and NixOS read even with --rcfile, and sources RCFILE
start() {
  S=$1
  "${TM[@]}" new-session -d -s "$S" -x 120 -y 40 -c "$H" "$T/shell.sh"
  "${TM[@]}" set-option -t "$S" remain-on-exit on > /dev/null
  if wait_prompt -1 '^bash-[0-9.]+\$$' 10 && step rc ". '$2'" "${3:-$P_ANY}" 10; then
    pass "shell starts"
    save start
  else
    fail "shell starts"
    save start
    "${TM[@]}" capture-pane -p -t "$S"
    "${TM[@]}" kill-server
    exit 1
  fi
}

stop() {
  save end
  "${TM[@]}" kill-session -t "$S"
  wait_workers 15 > /dev/null || true
  rm -rf "$ASYNC"
}

# step NAME LINE [REGEX [SECONDS]]: types LINE, presses Enter, and waits for
# the next prompt.  It sets OUTPUT to what the pane shows from the typed line
# on, ELAPSED to the milliseconds until the prompt, and PROMPT to the new
# prompt line.
step() {
  local name=$1 keys=$2 re=${3:-$P_ANY} limit=${4:-15} m t0
  m=$(abs)
  t0=$(now)
  [ -z "$keys" ] || "${TM[@]}" send-keys -t "$S" -l "$keys"
  "${TM[@]}" send-keys -t "$S" Enter
  if wait_prompt "$m" "$re" "$limit"; then
    STEP_OK=1
  else
    STEP_OK=0
    fail "$name: no prompt matching $re within ${limit}s"
    diag "$name failed"
  fi
  ELAPSED=$(($(now) - t0))
  OUTPUT=$(since "$m")
  PROMPT=$(curline)
  echo "[$S] $name: ${ELAPSED}ms" >> "$OUT/timings.txt"
  save "$name"
}

has() { printf '%s\n' "$OUTPUT" | grep -Eq -- "$1"; }
hasnt() { ! has "$1"; }
count() { printf '%s\n' "$OUTPUT" | grep -Ec -- "$1"; }
prompt_is() { [ "$PROMPT" = "$1" ]; }
faster() { [ "$ELAPSED" -lt "$1" ]; }
slower() { [ "$ELAPSED" -ge "$1" ]; }
file_is() { [ "$(cat "$1")" = "$2" ]; }

workers() { pgrep -f "async-load $ASYNC" > /dev/null; }
# diag LABEL: records the jobs and workers in diag.txt
diag() {
  {
    echo "=== [$S] $1 at $(now)"
    ls -la "$ASYNC"/* 2>&1
    for f in "$ASYNC"/*/log "$ASYNC"/*/result.json; do
      [ -f "$f" ] && { echo "--- $f"; cat "$f"; echo; }
    done
    ps -eo pid,pgid,etime,args | grep '[a]sync-load'
  } >> "$OUT/diag.txt" 2>&1
  return 0
}
# wait_workers SECONDS: waits until no worker runs
wait_workers() {
  local start
  start=$(now)
  diag "wait_workers start"
  while workers; do
    if [ $(($(now) - start)) -ge $(($1 * 1000)) ]; then
      diag "wait_workers timeout"
      return 1
    fi
    sleep 0.2
  done
  diag "wait_workers done after $(($(now) - start))ms"
  return 0
}
jobs_left() { find "$ASYNC" -mindepth 1 -maxdepth 1 2> /dev/null | wc -l | tr -d ' '; }

# Main scenario
#
s_main() {
  config 300ms
  cat > "$T/rc-main" << 'EOF'
PS1='[$?] \w \$ '
eval "$(direnv hook bash)"
EOF
  config 300ms
  start main "$T/rc-main"
  step ps1-before 'printf "%s" "$PS1" > "$T_OUT/ps1.before"'
  # 1. cd starts a background load
  step 1-cd 'cd ~/proj'
  expect "1: loading message" has '^direnv: loading ~/proj/\.envrc in the background$'
  expect "1: prompt has prefix" prompt_is '(direnv: loading) [0] ~/proj $'
  expect "1: prompt back within 2s (${ELAPSED}ms)" faster 2000
  step 1-ps1 'printf "%s" "$PS1" > "$T_OUT/ps1.loading"'
  expect "1: PS1 is prefix plus original" file_is "$OUT/ps1.loading" "(direnv: loading) $(cat "$OUT/ps1.before")"
  # 2. Commands run at once while loading
  step 2-ls 'ls'
  expect "2: ls runs at once (${ELAPSED}ms)" faster 1500
  expect "2: ls lists sub" has '^sub$'
  expect "2: prefix stays after ls" prompt_is '(direnv: loading) [0] ~/proj $'
  step 2-cd-sub 'cd sub'
  expect "2: cd sub runs at once (${ELAPSED}ms)" faster 1500
  expect "2: prefix stays in sub" prompt_is '(direnv: loading) [0] ~/proj/sub $'
  step 2-cd-up 'cd ..'
  expect "2: cd .. runs at once (${ELAPSED}ms)" faster 1500
  step 2-echo 'echo "S2:SLOW=${SLOW:-unset}"'
  expect "2: SLOW unset while loading" has '^S2:SLOW=unset$'
  expect "2: prefix stays after echo" prompt_is '(direnv: loading) [0] ~/proj $'
  expect "2: no export yet" hasnt 'direnv: export'
  step 2-false 'false' "$P_LOAD"
  expect "2: \$? reaches PS1 while loading" prompt_is '(direnv: loading) [1] ~/proj $'
  step 2-enter '' "$P_LOAD"
  expect "2: Enter keeps one prefix" prompt_is '(direnv: loading) [1] ~/proj $'
  # 3. The load ends; bash shows nothing until the next prompt
  m=$(abs)
  expect "3: worker finishes" wait_workers 15
  sleep 1.5
  OUTPUT=$(since "$m")
  PROMPT=$(curline)
  save 3-finished-idle
  expect "3: idle screen unchanged after the load" prompt_is '(direnv: loading) [1] ~/proj $'
  expect "3: no export before Enter" hasnt 'direnv: export'
  step 3-enter '' "$P_PLAIN"
  expect "3: replayed loading line" has '^direnv: loading ~/proj/\.envrc$'
  expect "3: export line" has '^direnv: export \+SLOW$'
  expect "3: prefix gone, status kept" prompt_is '[1] ~/proj $'
  step 3-echo 'echo "S3:SLOW=$SLOW"' "$P_PLAIN"
  expect "3: SLOW=done" has '^S3:SLOW=done$'
  step 3-ps1 'printf "%s" "$PS1" > "$T_OUT/ps1.after3"'
  expect "10: PS1 restored exactly after a load" file_is "$OUT/ps1.after3" "$(cat "$OUT/ps1.before")"
  # 4. A line typed at the loading prompt survives the end of the load, and
  # runs without the new environment
  step 4-unload 'cd /' "$P_PLAIN"
  expect "4: unloading message" has '^direnv: unloading$'
  step 4-cd 'cd ~/proj' "$P_LOAD"
  "${TM[@]}" send-keys -t "$S" -l 'echo "S4:typed SLOW=${SLOW:-unset}"'
  expect "4: worker finishes" wait_workers 15
  sleep 1.5
  save 4-typed-finished
  PROMPT=$(curline)
  expect "4: typed text survives the end of the load" prompt_is '(direnv: loading) [0] ~/proj $ echo "S4:typed SLOW=${SLOW:-unset}"'
  step 4-enter '' "$P_PLAIN"
  expect "4: typed command runs" has '^S4:typed SLOW='
  expect "4: command typed at a stale prompt runs without the new env (limitation)" has '^S4:typed SLOW=unset$'
  expect "4: the following prompt applies the env" has '^direnv: export \+SLOW$'
  expect "4: the export comes after the command output" eval "printf '%s\n' \"\$OUTPUT\" | sed -n '/^S4:typed/,\$p' | grep -q '^direnv: export +SLOW\$'"
  expect "4: prefix gone" prompt_is '[0] ~/proj $'
  step 4-echo 'echo "S4b:SLOW=$SLOW"' "$P_PLAIN"
  expect "4: SLOW=done after the next prompt" has '^S4b:SLOW=done$'
  # 5. Cancel by leaving while loading
  step 5-unload 'cd /' "$P_PLAIN"
  step 5-proj 'cd ~/proj' "$P_LOAD"
  expect "5: proj loads in the background" has 'loading ~/proj/\.envrc in the background'
  step 5-other 'cd ~/other' "$P_LOAD"
  expect "5: other loads in the background" has 'loading ~/other/\.envrc in the background'
  expect "5: cd other within 2s (${ELAPSED}ms)" faster 2000
  m5=$(abs)
  step 5-root 'cd /' "$P_ANY"
  expect "5: no prefix after leaving" prompt_is '[0] / $'
  sleep 1
  expect "5: no worker after a second" eval '! workers'
  expect "5: no job directory left" eval '[ "$(jobs_left)" = 0 ]'
  step 5-pgrep 'pgrep -f async-load; echo "S5:pgrep=$? jobs=$(ls -A "$XDG_CACHE_HOME/direnv/async" | wc -l)"'
  expect "5: pgrep in the shell finds nothing" has '^S5:pgrep=1 jobs= *0$'
  sleep 6
  step 5-later '' "$P_PLAIN"
  step 5-later2 'echo "S5:SLOW=${SLOW:-unset} OTHER=${OTHER:-unset} L=${DIRENV_LOADING:-unset}"' "$P_PLAIN"
  OUTPUT=$(since "$m5")
  expect "5: no export after the cancel" hasnt 'direnv: export'
  expect "5: nothing applied" has '^S5:SLOW=unset OTHER=unset L=unset$'
  # 6. Reload keeps the old environment until the new one is ready
  step 6-proj 'cd ~/proj' "$P_LOAD"
  expect "6: worker finishes" wait_workers 15
  step 6-apply '' "$P_PLAIN"
  expect "6: loaded" has '^direnv: export \+SLOW$'
  step 6-touch 'sleep 1; touch .envrc' "$P_ANY"
  expect "6: reload starts in the background" has 'loading ~/proj/\.envrc in the background'
  expect "6: prefix while reloading" prompt_is '(direnv: loading) [0] ~/proj $'
  step 6-echo 'echo "S6:SLOW=${SLOW:-unset}"' "$P_LOAD"
  expect "6: SLOW stays done while reloading" has '^S6:SLOW=done$'
  expect "6: worker finishes" wait_workers 15
  step 6-apply2 '' "$P_PLAIN"
  expect "6: reload applied" has '^direnv: export \+SLOW$|^direnv: export ~SLOW$'
  step 6-echo2 'echo "S6b:SLOW=${SLOW:-unset} L=${DIRENV_LOADING:-unset}"' "$P_PLAIN"
  expect "6: SLOW done after reload" has '^S6b:SLOW=done L=unset$'
  # 7. Ctrl-C in the wait window
  config 5s
  step 7-unload 'cd /' "$P_PLAIN"
  m=$(abs)
  "${TM[@]}" send-keys -t "$S" -l 'cd ~/proj'
  "${TM[@]}" send-keys -t "$S" Enter
  sleep 1
  t0=$(now)
  "${TM[@]}" send-keys -t "$S" C-c
  if wait_prompt "$m" "$P_ANY" 15; then :; else fail "7: no prompt after C-c"; fi
  ELAPSED=$(($(now) - t0))
  sleep 0.5
  OUTPUT=$(since "$m")
  PROMPT=$(curline)
  echo "[$S] 7-ctrl-c: ${ELAPSED}ms" >> "$OUT/timings.txt"
  save 7-ctrl-c
  expect "7: prompt back at once after C-c (${ELAPSED}ms)" faster 1500
  expect "7: prompt has prefix after C-c" prompt_is '(direnv: loading) [0] ~/proj $'
  expect "7: one background message" eval '[ "$(count "in the background")" = 1 ]'
  expect "7: one job" eval '[ "$(jobs_left)" = 1 ]'
  expect "7: no bash warning" hasnt 'warning|bad value|bash: '
  step 7-echo 'echo "S7:SLOW=${SLOW:-unset} L=${DIRENV_LOADING:+set}"' "$P_ANY"
  expect "7: still loading after C-c" has '^S7:SLOW=unset L=set$'
  expect "7: worker finishes" wait_workers 15
  step 7-apply '' "$P_ANY"
  expect "7: load completes after C-c" has '^direnv: export \+SLOW$'
  expect "7: prefix gone after C-c load" prompt_is '[0] ~/proj $'
  step 7-trap 'trap -p INT > "$T_OUT/trap.main"; echo "S7:trap=$(trap -p INT | wc -c)"'
  expect "7: SIGINT trap still default" has '^S7:trap= *0$'
  # 8. DIRENV_LOADING_PROMPT
  config 300ms
  step 8-unload 'cd /' "$P_PLAIN"
  step 8-empty 'DIRENV_LOADING_PROMPT=' "$P_PLAIN"
  step 8-cd 'cd ~/proj' "$P_PLAIN"
  expect "8: empty: loading message" has 'in the background'
  expect "8: empty: no prefix" prompt_is '[0] ~/proj $'
  expect "8: worker finishes" wait_workers 15
  step 8-apply '' "$P_PLAIN"
  expect "8: empty: applied" has '^direnv: export \+SLOW$'
  step 8-unload2 'cd /' "$P_PLAIN"
  step 8-exported 'export DIRENV_LOADING_PROMPT=' "$P_PLAIN"
  step 8-cd2 'cd ~/proj' "$P_PLAIN"
  expect "8: exported empty: loading message" has 'in the background'
  expect "8: exported empty: no prefix" prompt_is '[0] ~/proj $'
  expect "8: worker finishes" wait_workers 15
  step 8-apply2 '' "$P_PLAIN"
  step 8-unload3 'cd /' "$P_PLAIN"
  step 8-wait "DIRENV_LOADING_PROMPT='[wait] '" "$P_PLAIN"
  step 8-cd3 'cd ~/proj' '^\[wait\] \[0\] ~/proj \$$'
  expect "8: custom prefix" prompt_is '[wait] [0] ~/proj $'
  step 8-enter '' '^\[wait\] \[0\] ~/proj \$$'
  expect "8: custom prefix does not stack" prompt_is '[wait] [0] ~/proj $'
  expect "8: worker finishes" wait_workers 15
  step 8-apply3 '' "$P_PLAIN"
  expect "8: custom prefix gone" prompt_is '[0] ~/proj $'
  step 8-reset 'unset DIRENV_LOADING_PROMPT' "$P_PLAIN"
  # 9. Synchronous loads without async
  config off
  step 9-unload 'cd /' "$P_PLAIN"
  step 9-cd 'cd ~/proj' "$P_PLAIN" 20
  expect "9: async=false blocks for the load (${ELAPSED}ms)" slower 5500
  expect "9: async=false loads in the foreground" has '^direnv: export \+SLOW$'
  expect "9: async=false prints no background message" hasnt 'in the background'
  step 9-check 'echo "S9:L=${DIRENV_LOADING-notset} SLOW=$SLOW"' "$P_PLAIN"
  expect "9: async=false never sets DIRENV_LOADING" has '^S9:L=notset SLOW=done$'
  config none
  step 9-unload2 'cd /' "$P_PLAIN"
  step 9-cd2 'cd ~/proj' "$P_PLAIN" 20
  expect "9: no direnv.toml blocks for the load (${ELAPSED}ms)" slower 5500
  expect "9: no direnv.toml prints no background message" hasnt 'in the background'
  step 9-check2 'echo "S9b:L=${DIRENV_LOADING-notset}"' "$P_PLAIN"
  expect "9: no direnv.toml never sets DIRENV_LOADING" has '^S9b:L=notset$'
  # 10. PS1 and $? after all of this
  step 10-false 'false' "$P_PLAIN"
  expect "10: \$? reaches PS1" prompt_is '[1] ~/proj $'
  step 10-ps1 'printf "%s" "$PS1" > "$T_OUT/ps1.after"' "$P_PLAIN"
  expect "10: PS1 restored exactly at the end" file_is "$OUT/ps1.after" "$(cat "$OUT/ps1.before")"
  step 10-vars 'declare -p _direnv_prompt_prefix 2>&1 | tee "$T_OUT/prefix-var.main"' "$P_PLAIN"
  stop
}

# Exit status seen by a later PROMPT_COMMAND entry and by PS1, with
# PROMPT_COMMAND as a string
#
s_pcstr() {
  config 300ms
  cat > "$T/rc-pcstr" << 'EOF'
PS1='[$?] \w \$ '
PROMPT_COMMAND='_pc=$?; echo "PC:$_pc" >> "$T_OUT/pc-string.log"'
eval "$(direnv hook bash)"
EOF
  config 300ms
  start pcstr "$T/rc-pcstr"
  last_pc() { [ "$(tail -n 1 "$OUT/pc-string.log")" = "PC:$1" ]; }
  step pc-decl 'declare -p PROMPT_COMMAND > "$T_OUT/pc-string.decl"'
  expect "pcstr: hook runs first" grep -q '_direnv_hook;_pc=' "$OUT/pc-string.decl"
  step pc-false 'false' "$P_PLAIN"
  expect "pcstr: idle: later entry sees 1" last_pc 1
  expect "pcstr: idle: PS1 sees 1" prompt_is '[1] ~ $'
  step pc-cd 'cd ~/proj' "$P_LOAD"
  expect "pcstr: start: later entry sees 0" last_pc 0
  step pc-exit3 '(exit 3)' "$P_LOAD"
  expect "pcstr: loading: later entry sees 3" last_pc 3
  expect "pcstr: loading: PS1 sees 3" prompt_is '(direnv: loading) [3] ~/proj $'
  expect "pcstr: worker finishes" wait_workers 15
  step pc-exit5 '(exit 5)' "$P_PLAIN"
  expect "pcstr: applied: export line" has '^direnv: export \+SLOW$'
  expect "pcstr: applied: later entry sees 5" last_pc 5
  expect "pcstr: applied: PS1 sees 5" prompt_is '[5] ~/proj $'
  step pc-unload '(exit 4); cd /' "$P_PLAIN"
  expect "pcstr: unload: later entry sees 0 from cd" last_pc 0
  step pc-rehook 'eval "$(direnv hook bash)"; eval "$(direnv hook bash)"; declare -p PROMPT_COMMAND > "$T_OUT/pc-string.decl2"' "$P_PLAIN"
  expect "pcstr: hook added once after re-eval" cmp -s "$OUT/pc-string.decl" "$OUT/pc-string.decl2"
  stop
}

# Same with PROMPT_COMMAND as an array (bash 5.1 and later)
#
s_pcarr() {
  config 300ms
  if [ "$BASH_MAJOR_MINOR" -ge 501 ]; then
    cat > "$T/rc-pcarr" << 'EOF'
PS1='[$?] \w \$ '
PROMPT_COMMAND=('_pc=$?; echo "PCA:$_pc" >> "$T_OUT/pc-array.log"')
eval "$(direnv hook bash)"
EOF
    start pcarr "$T/rc-pcarr"
    last_pca() { [ "$(tail -n 1 "$OUT/pc-array.log")" = "PCA:$1" ]; }
    step pca-decl 'declare -p PROMPT_COMMAND > "$T_OUT/pc-array.decl"'
    expect "pcarr: hook is the first element" grep -q '^declare -a PROMPT_COMMAND=(\[0\]="_direnv_hook" \[1\]=' "$OUT/pc-array.decl"
    step pca-false 'false' "$P_PLAIN"
    expect "pcarr: idle: later element sees 1" last_pca 1
    step pca-cd 'cd ~/proj' "$P_LOAD"
    expect "pcarr: loading message" has 'in the background'
    step pca-exit3 '(exit 3)' "$P_LOAD"
    expect "pcarr: loading: later element sees 3" last_pca 3
    expect "pcarr: loading: PS1 sees 3" prompt_is '(direnv: loading) [3] ~/proj $'
    step pca-enter '' "$P_LOAD"
    expect "pcarr: prefix does not stack" prompt_is '(direnv: loading) [3] ~/proj $'
    expect "pcarr: worker finishes" wait_workers 15
    step pca-exit5 '(exit 5)' "$P_PLAIN"
    expect "pcarr: applied: export line" has '^direnv: export \+SLOW$'
    expect "pcarr: applied: later element sees 5" last_pca 5
    expect "pcarr: applied: PS1 sees 5" prompt_is '[5] ~/proj $'
    step pca-rehook 'eval "$(direnv hook bash)"; eval "$(direnv hook bash)"; declare -p PROMPT_COMMAND > "$T_OUT/pc-array.decl2"' "$P_PLAIN"
    expect "pcarr: hook added once after re-eval" cmp -s "$OUT/pc-array.decl" "$OUT/pc-array.decl2"
    stop
  else
    S=pcarr
    log "skip: [pcarr] bash $BASH_MAJOR_MINOR has no PROMPT_COMMAND arrays"
  fi
}

# PS1 with escapes, \u@\h \w, and command substitutions
#
s_ps1() {
  config 300ms
  cat > "$T/rc-ps1" << 'EOF'
PS1='\[\e[1;32m\]\u@\h\[\e[0m\] \w $(echo "sub$((1 + 1))") \[\e[33m\]\$\[\e[0m\] '
eval "$(direnv hook bash)"
EOF
  P_FANCY='^(\(direnv: loading\) )?[^ ]+@[^ ]+ [^ ]+ sub2 \$( .*)?$'
  XS=$(printf 'x%.0s' $(seq 1 150))
  start ps1 "$T/rc-ps1" "$P_FANCY"
  # Control without the prefix: a long line that readline redraws across the
  # wrap after C-a shows whether readline knows the width of the prompt
  long_line control '^[^ ]+@[^ ]+ ~ sub2 \$ echo '
  CONTROL_OK=$LONG_OK
  if [ "$CONTROL_OK" = 1 ]; then
    pass "ps1: control: long line redraws in place without the prefix"
  else
    log "note: [ps1] readline garbles the long line even without the prefix"
  fi
  # Same with a line that is 18 characters longer, the width of the prefix
  long_line control-wider '^[^ ]+@[^ ]+ ~ sub2 \$ echo ' "$XS$(printf 'y%.0s' $(seq 1 18))"
  WIDER_OK=$LONG_OK
  step ps1-before 'printf "%s" "$PS1" > "$T_OUT/ps1-fancy.before"' "$P_FANCY"
  step ps1-cd 'cd ~/proj' '^\(direnv: loading\) [^ ]+@[^ ]+ ~/proj sub2 \$$'
  expect "ps1: prefix in front of the rendered prompt" eval '[[ $PROMPT =~ ^\(direnv:\ loading\)\ [^\ ]+@[^\ ]+\ ~/proj\ sub2\ \$$ ]]'
  step ps1-during 'printf "%s" "$PS1" > "$T_OUT/ps1-fancy.during"' "$P_FANCY"
  expect "ps1: PS1 is prefix plus original" file_is "$OUT/ps1-fancy.during" "(direnv: loading) $(cat "$OUT/ps1-fancy.before")"
  for i in 1 2 3; do step "ps1-enter$i" '' "$P_FANCY"; done
  expect "ps1: one prefix after repeated prompts" eval '[ "$(printf "%s\n" "$PROMPT" | grep -o "(direnv: loading)" | wc -l | tr -d " ")" = 1 ]'
  long_line loading '^\(direnv: loading\) [^ ]+@[^ ]+ ~/proj sub2 \$ echo '
  LOADING_OK=$LONG_OK
  expect "ps1: worker finishes" wait_workers 15
  step ps1-apply '' '^[^( ]+@[^ ]+ ~/proj sub2 \$$'
  expect "ps1: export line" has '^direnv: export \+SLOW$'
  step ps1-after 'printf "%s" "$PS1" > "$T_OUT/ps1-fancy.after"' "$P_FANCY"
  expect "ps1: PS1 restored exactly" cmp -s "$OUT/ps1-fancy.before" "$OUT/ps1-fancy.after"
  # Second control: the same PS1 with the same text in front, set by hand
  # while nothing loads, which shows what readline makes of that prompt
  step ps1-manual 'PS1="(direnv: loading) $PS1"' '^\(direnv: loading\) [^ ]+@[^ ]+ ~/proj sub2 \$$'
  long_line manual '^\(direnv: loading\) [^ ]+@[^ ]+ ~/proj sub2 \$ echo '
  MANUAL_OK=$LONG_OK
  step ps1-unmanual 'PS1=${PS1#"(direnv: loading) "}' "$P_FANCY"
  log "note: [ps1] long line redraws in place: without prefix $CONTROL_OK, without prefix but 18 more characters $WIDER_OK, loading $LOADING_OK, same PS1 by hand $MANUAL_OK"
  expect "ps1: long line redraws as with the same PS1 set by hand" [ "$LOADING_OK" = "$MANUAL_OK" ]
  stop
}
# long_line NAME REGEX [CHARS]: types CHARS (default XS), goes back with
# C-a, inserts "echo ", and runs the line.  It sets LONG_OK to 1 if the line on
# screen matches REGEX followed by CHARS, and checks that the line runs.
long_line() {
  local m typed xs=${3:-$XS}
  m=$(abs)
  "${TM[@]}" send-keys -t "$S" -l "$xs"
  sleep 0.3
  "${TM[@]}" send-keys -t "$S" C-a
  sleep 0.3
  "${TM[@]}" send-keys -t "$S" -l 'echo '
  sleep 0.5
  save "long-$1-typed"
  typed=$(since_joined "$m" | head -n 1)
  if [[ $typed =~ $2$xs$ ]]; then LONG_OK=1; else LONG_OK=0; fi
  step "long-$1" '' "$P_FANCY"
  OUTPUT=$(since_joined "$m")
  expect "ps1: $1: long line runs whole" has "^$xs\$"
}

# Prompt framework that rewrites PS1 after direnv's hook
#
s_fwafter() {
  config 300ms
  cat > "$T/rc-fwafter" << 'EOF'
PS1='[$?] \w \$ '
_fw() { local s=$?; PS1="fw[$s] \w \$ "; }
PROMPT_COMMAND=_fw
eval "$(direnv hook bash)"
EOF
  P_FW='^(\(direnv: loading\) )?fw\[[0-9]+\] [^ ]+ \$$'
  start fwafter "$T/rc-fwafter" "$P_FW"
  step fwa-cd 'cd ~/proj' "$P_FW"
  expect "fwafter: loading message" has 'in the background'
  expect "fwafter: framework prompt, prefix vanished" prompt_is 'fw[0] ~/proj $'
  step fwa-false 'false' "$P_FW"
  expect "fwafter: framework sees \$? through direnv" prompt_is 'fw[1] ~/proj $'
  for i in 1 2 3; do step "fwa-enter$i" '' "$P_FW"; done
  step fwa-ps1 'printf "%s" "$PS1" > "$T_OUT/ps1-fwafter.during"' "$P_FW"
  expect "fwafter: no accumulation in PS1" file_is "$OUT/ps1-fwafter.during" 'fw[1] \w $ '
  expect "fwafter: worker finishes" wait_workers 15
  step fwa-apply '' "$P_FW"
  expect "fwafter: export line" has '^direnv: export \+SLOW$'
  expect "fwafter: prompt after load" prompt_is 'fw[0] ~/proj $'
  step fwa-echo 'echo "FWA:SLOW=$SLOW L=${DIRENV_LOADING:-unset} P=${_direnv_prompt_prefix:-empty}"' "$P_FW"
  expect "fwafter: state clean" has '^FWA:SLOW=done L=unset P=empty$'
  stop
}

# Prompt framework installed after direnv, which runs before direnv's hook
#
s_fwbefore() {
  config 300ms
  cat > "$T/rc-fwbefore" << 'EOF'
PS1='[$?] \w \$ '
eval "$(direnv hook bash)"
_fw() { local s=$?; PS1="fw[$s] \w \$ "; return $s; }
PROMPT_COMMAND="_fw;$PROMPT_COMMAND"
EOF
  start fwbefore "$T/rc-fwbefore" "$P_FW"
  step fwb-cd 'cd ~/proj' "$P_FW"
  expect "fwbefore: prefix in front of the framework prompt" prompt_is '(direnv: loading) fw[0] ~/proj $'
  step fwb-false 'false' "$P_FW"
  expect "fwbefore: \$? kept" prompt_is '(direnv: loading) fw[1] ~/proj $'
  for i in 1 2 3; do step "fwb-enter$i" '' "$P_FW"; done
  expect "fwbefore: one prefix" prompt_is '(direnv: loading) fw[1] ~/proj $'
  expect "fwbefore: worker finishes" wait_workers 15
  step fwb-apply '' "$P_FW"
  expect "fwbefore: export line" has '^direnv: export \+SLOW$'
  expect "fwbefore: prefix gone" prompt_is 'fw[1] ~/proj $'
  stop
}

# Command that puts text in front of PS1 while loading, as the activate
# script of a Python virtual environment does
#
s_venv() {
  config 300ms
  cat > "$T/rc-venv" << 'EOF'
PS1='[$?] \w \$ '
eval "$(direnv hook bash)"
activate() { _OLD_PS1=$PS1; PS1="(venv) $PS1"; }
deactivate() { PS1=$_OLD_PS1; }
EOF
  start venv "$T/rc-venv"
  step venv-cd 'cd ~/proj' "$P_LOAD"
  step venv-activate 'activate' '^\(direnv: loading\) \(venv\) \[0\] ~/proj \$$'
  expect "venv: prefix in front of the venv" prompt_is '(direnv: loading) (venv) [0] ~/proj $'
  expect "venv: worker finishes" wait_workers 15
  step venv-apply '' '^\(venv\) \[0\] ~/proj \$$|^\(venv\) \(direnv: loading\) \[0\] ~/proj \$$'
  expect "venv: export line" has '^direnv: export \+SLOW$'
  expect "venv: prefix gone after the load" prompt_is '(venv) [0] ~/proj $'
  step venv-deactivate 'deactivate' "$P_ANY"
  log "note: [venv] after deactivate, which restores the PS1 saved while loading: '$PROMPT'"
  stop
}

# set -u in the interactive shell
#
s_nounset() {
  config 300ms
  cat > "$T/rc-nounset" << 'EOF'
set -u
PS1='[$?] \w \$ '
eval "$(direnv hook bash)"
EOF
  start nounset "$T/rc-nounset"
  step nu-cd 'cd ~/proj' "$P_LOAD"
  step nu-enter '' "$P_LOAD"
  step nu-other 'cd ~/other' "$P_LOAD"
  step nu-proj 'cd ~/proj' "$P_LOAD"
  expect "nounset: worker finishes" wait_workers 15
  step nu-apply '' "$P_PLAIN"
  expect "nounset: export line" has '^direnv: export \+SLOW$'
  step nu-touch 'sleep 1; touch .envrc' "$P_LOAD"
  expect "nounset: worker finishes" wait_workers 15
  step nu-apply2 '' "$P_PLAIN"
  step nu-custom "DIRENV_LOADING_PROMPT='[w] '; cd /" "$P_PLAIN"
  step nu-cd2 'cd ~/proj' '^\[w\] \[0\] ~/proj \$$'
  step nu-root 'cd /' "$P_PLAIN"
  step nu-unset 'unset DIRENV_LOADING_PROMPT PS1; PS1="[\$?] \w \$ "' "$P_PLAIN"
  step nu-cd3 'cd ~/proj' "$P_LOAD"
  step nu-root2 'cd /' "$P_PLAIN"
  OUTPUT=$("${TM[@]}" capture-pane -p -t "$S" -S - -E -)
  expect "nounset: no unbound variable error" hasnt 'unbound variable'
  expect "nounset: no bash error" hasnt '^bash: |^-?bash[-0-9.]*: '
  stop
}

# A SIGINT trap of the user's own, and Ctrl-C in the wait window
#
s_trap() {
  ctrl_c_case trap "trap 'echo USERTRAP' INT"
}
s_trapign() {
  ctrl_c_case trapign "trap '' INT"
}
# ctrl_c_case SESSION TRAP: presses Ctrl-C in the wait window of a shell
# whose rc file sets TRAP for SIGINT
ctrl_c_case() {
  config 300ms
  {
    echo "PS1='[\$?] \\w \\\$ '"
    echo "$2"
    echo 'eval "$(direnv hook bash)"'
  } > "$T/rc-$1"
  config 5s
  start "$1" "$T/rc-$1"
  step trap-before 'trap -p INT > "$T_OUT/'"$1"'.before"' "$P_PLAIN"
  m=$(abs)
  "${TM[@]}" send-keys -t "$S" -l 'cd ~/proj'
  "${TM[@]}" send-keys -t "$S" Enter
  sleep 1
  t0=$(now)
  "${TM[@]}" send-keys -t "$S" C-c
  if wait_prompt "$m" "$P_ANY" 15; then :; else fail "$1: no prompt after C-c"; fi
  ELAPSED=$(($(now) - t0))
  sleep 0.5
  OUTPUT=$(since "$m")
  PROMPT=$(curline)
  echo "[$S] $1-ctrl-c: ${ELAPSED}ms" >> "$OUT/timings.txt"
  save ctrl-c
  expect "$1: prompt back at once after C-c (${ELAPSED}ms)" faster 1500
  expect "$1: prefix after C-c" prompt_is '(direnv: loading) [0] ~/proj $'
  expect "$1: one job" eval '[ "$(jobs_left)" = 1 ]'
  expect "$1: no bash warning" hasnt 'warning|bad value|bash: '
  if has '^USERTRAP$'; then log "note: [$1] user's INT trap ran during the wait"; else log "note: [$1] no user INT trap ran during the wait"; fi
  step trap-after 'trap -p INT > "$T_OUT/'"$1"'.after"' "$P_ANY"
  expect "$1: SIGINT trap restored" cmp -s "$OUT/$1.before" "$OUT/$1.after"
  expect "$1: worker finishes" wait_workers 15
  step trap-apply '' "$P_PLAIN"
  expect "$1: load completes" has '^direnv: export \+SLOW$'
  stop
}

# Ctrl-C in the wait window of a synchronous load, which stops the load
#
s_sync() {
  config 300ms
  config off
  start sync "$T/rc-main"
  m=$(abs)
  "${TM[@]}" send-keys -t "$S" -l 'cd ~/proj'
  "${TM[@]}" send-keys -t "$S" Enter
  sleep 1
  t0=$(now)
  "${TM[@]}" send-keys -t "$S" C-c
  if wait_prompt "$m" "$P_ANY" 15; then :; else fail "sync: no prompt after C-c"; fi
  ELAPSED=$(($(now) - t0))
  sleep 0.5
  OUTPUT=$(since "$m")
  PROMPT=$(curline)
  echo "[$S] sync-ctrl-c: ${ELAPSED}ms" >> "$OUT/timings.txt"
  save sync-ctrl-c
  log "note: [sync] C-c of a synchronous load: prompt after ${ELAPSED}ms, $(count '^direnv: loading') loading line(s), prompt '$PROMPT'"
  expect "sync: C-c stops a synchronous load within 2s (${ELAPSED}ms)" faster 2000
  expect "sync: no bash warning" hasnt 'warning|bad value|bash: '
  step sync-again '' "$P_ANY" 20
  log "note: [sync] next Enter after C-c: ${ELAPSED}ms, $(printf '%s' "$OUTPUT" | grep '^direnv' | tr '\n' '|')"
  stop
}

# A nested shell inherits DIRENV_LOADING
#
s_nested() {
  config 300ms
  start nested "$T/rc-main"
  step nest-cd 'cd ~/proj' "$P_LOAD"
  step nest-bash "'$BASH_UT' --noprofile --norc -i" '^bash-[0-9.]+\$$'
  step nest-rc ". '$T/rc-main'" "$P_LOAD"
  expect "nested: inner shell shows the prefix" prompt_is '(direnv: loading) [0] ~/proj $'
  expect "nested: worker finishes" wait_workers 15
  step nest-apply '' "$P_ANY"
  log "note: [nested] inner shell applies the result: $(has 'direnv: export' && echo yes || echo no)"
  step nest-exit 'exit' "$P_ANY"
  log "note: [nested] outer prompt after the inner shell took the result: '$PROMPT'"
  if has 'in the background'; then log "note: [nested] outer shell starts the load again"; fi
  step nest-outer '' "$P_ANY"
  expect "nested: worker finishes" wait_workers 15
  step nest-outer2 '' "$P_ANY"
  log "note: [nested] outer shell then: $(printf '%s' "$OUTPUT" | grep '^direnv' | tr '\n' '|')"
  stop
}

SECTIONS=${SECTIONS:-main pcstr pcarr ps1 fwafter fwbefore venv nounset trap trapign sync nested}
for section in $SECTIONS; do
  "s_$section"
done

"${TM[@]}" kill-server 2> /dev/null || true
log "failures: $FAILS"
[ "$FAILS" -eq 0 ]
