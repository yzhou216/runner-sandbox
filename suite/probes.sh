#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Probes of asynchronous loading that direnv's test suites do not reach,
# with `direnv export bash --async=$$` called and evaluated the way the bash
# hook does, but without a terminal:
#
#   suite/probes.sh SOURCE_DIR OUT_DIR
#
# An .envrc that sleeps 2 seconds loads with async_timeout = "200ms".  Each
# check prints PASS or FAIL to OUT_DIR/probes.log, next to the stdout and
# stderr of every export.  It exits 1 if any check failed.
set -uo pipefail
src=$(cd "$1" && pwd) out=$(mkdir -p "$2" && cd "$2" && pwd)
root=$(mktemp -d)
(cd "$src" && go build -o "$root/bin/direnv" .) || exit 1

export PATH=$root/bin:$PATH HOME=$root/home
export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share XDG_CACHE_HOME=$HOME/.cache
unset DIRENV_CONFIG DIRENV_DIR DIRENV_FILE DIRENV_DIFF DIRENV_WATCHES DIRENV_LOADING FOO
jobs_dir=$XDG_CACHE_HOME/direnv/async
mkdir -p "$XDG_CONFIG_HOME/direnv" "$HOME/proj"
config() {
  printf '[global]\nasync = true\nasync_timeout = "%s"\n' "$1" > "$XDG_CONFIG_HOME/direnv/direnv.toml"
}
config 200ms
printf 'sleep 2\nexport FOO=bar\n' > "$HOME/proj/.envrc"
direnv allow "$HOME/proj"

status=0
log=$out/probes.log
: > "$log"
check() {
  local name=$1
  shift
  if "$@"; then
    echo "PASS $name" | tee -a "$log"
  else
    echo "FAIL $name" | tee -a "$log"
    status=1
  fi
}
# Helpers for check, which calls them through "$@"
# shellcheck disable=SC2329
not() { ! "$@"; }
# shellcheck disable=SC2329
no_jobs() { [ -z "$(ls "$jobs_dir" 2> /dev/null)" ]; }
# shellcheck disable=SC2329
worker_running() { pgrep -f "async-load $jobs_dir/" > /dev/null; }
# Runs and evaluates an export as the bash hook does, keeping its output
step() {
  direnv export bash --async=$$ > "$out/$1.out" 2> "$out/$1.err"
  echo "exit status $?" >> "$out/$1.err"
  eval "$(cat "$out/$1.out")"
}
reset() {
  cd "$HOME" && step "$1-reset"
  direnv async-wait
  cd "$HOME/proj" || exit 1
}

echo "## a slow load goes to the background and is applied later" | tee -a "$log"
cd "$HOME/proj" || exit 1
step 1-start
check "the first export says it loads in the background" grep -q 'in the background' "$out/1-start.err"
check "DIRENV_LOADING is set" test -n "${DIRENV_LOADING:-}"
check "FOO is not set yet" test -z "${FOO:-}"
step 1-running
check "an export while loading prints no code" test ! -s "$out/1-running.out"
direnv async-wait
step 1-apply
check "FOO=bar once the worker has finished" test "${FOO:-}" = bar
check "DIRENV_LOADING is unset" test -z "${DIRENV_LOADING:-}"
check "the log of the load is replayed" grep -q 'direnv: loading' "$out/1-apply.err"
check "the job directory is removed" no_jobs

echo "## a reload keeps the environment, and leaving cancels it" | tee -a "$log"
touch .envrc
step 2-reload
check "a reload goes to the background" test -n "${DIRENV_LOADING:-}"
check "the old FOO stays while reloading" test "${FOO:-}" = bar
check "the worker runs" worker_running
cd "$HOME" || exit 1
step 2-leave
check "leaving unloads FOO" test -z "${FOO:-}"
check "leaving unsets DIRENV_LOADING" test -z "${DIRENV_LOADING:-}"
sleep 0.5
check "the worker is stopped" not worker_running
check "the job directory is removed" no_jobs

echo "## an export without --async leaves the job alone" | tee -a "$log"
cd "$HOME/proj" || exit 1
step 3-start
direnv export json > "$out/3-json.out" 2> "$out/3-json.err"
check "export json loads in the foreground" grep -q '"FOO": "bar"' "$out/3-json.out"
check "the job is still there" not no_jobs
direnv async-wait
step 3-apply
check "the hook then applies the job" test "${FOO:-}" = bar
check "the job directory is removed" no_jobs

echo "## Ctrl-C stops waiting and leaves the worker running" | tee -a "$log"
reset 4
config 10s
start=$(date +%s)
direnv export bash --async=$$ > "$out/4-interrupt.out" 2> "$out/4-interrupt.err" &
pid=$!
sleep 0.5
kill -INT "$pid"
wait "$pid"
echo "exit status $? after $(($(date +%s) - start))s" >> "$out/4-interrupt.err"
check "the export returns at once" test "$(($(date +%s) - start))" -lt 2
check "it sets DIRENV_LOADING" grep -q DIRENV_LOADING "$out/4-interrupt.out"
check "the worker keeps running" worker_running
eval "$(cat "$out/4-interrupt.out")"
direnv async-wait
step 4-apply
check "the load is applied later" test "${FOO:-}" = bar
config 200ms

echo "## a shell started while loading inherits DIRENV_LOADING" | tee -a "$log"
reset 5
step 5-start
check "the parent loads in the background" test -n "${DIRENV_LOADING:-}"
bash -c 'direnv async-wait; eval "$(direnv export bash --async=$$)"; printf %s "${FOO:-}"' \
  > "$out/5-child.out" 2> "$out/5-child.err"
check "the child shell applies the load" test "$(cat "$out/5-child.out")" = bar
direnv async-wait
step 5-parent
check "the parent then gets FOO=bar" test "${FOO:-}" = bar
check "the parent does not load again" not grep -q 'in the background' "$out/5-parent.err"

echo "## a shell started while loading that works in another directory" | tee -a "$log"
reset 6
step 6-start
check "the parent loads in the background" test -n "${DIRENV_LOADING:-}"
(cd "$HOME" && bash -c 'eval "$(direnv export bash --async=$$)"; printf %s "${DIRENV_LOADING:-}"') \
  > "$out/6-child.out" 2> "$out/6-child.err"
check "the child shell drops the inherited DIRENV_LOADING" test ! -s "$out/6-child.out"
check "the worker of the parent keeps running" worker_running
direnv async-wait
step 6-parent
check "the parent then gets FOO=bar" test "${FOO:-}" = bar
check "the parent does not load again" not grep -q 'in the background' "$out/6-parent.err"
reset 6-end

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  { echo '```'; cat "$log"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
fi
exit "$status"
