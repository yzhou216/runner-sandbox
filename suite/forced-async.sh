#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs direnv's bash, zsh, and fish test suites with every `direnv export`
# turned into `direnv export --async` and asynchronous loading enabled:
#
#   suite/forced-async.sh SOURCE_DIR OUT_DIR
#
# The suites call the `direnv` at the root of SOURCE_DIR, so a wrapper takes
# its place there.  Before each export it puts `async = true` and a long
# `async_timeout` at the top of the direnv.toml in effect (top-level keys are
# read as [global] ones), and DIRENV_EXE_PATH makes direnv start its workers
# through the wrapper too, which logs every call.  With the long timeout every
# worker finishes in time, so each suite must pass exactly as it does without
# --async; the log shows that workers really ran.  An upstream source without
# asynchronous loading ignores the flag and the keys, which makes it the
# control.  It also checks that no job directory or worker is left behind.
set -uo pipefail
src=$(cd "$1" && pwd) out=$(mkdir -p "$2" && cd "$2" && pwd)
bin=$(mktemp -d)
cache=$(mktemp -d)
expect_async=false
[ -f "$src/internal/cmd/async.go" ] && expect_async=true

(cd "$src" && go build -o "$bin/direnv" .) || exit 1
{
  go version
  for shell in bash zsh fish; do "$shell" --version 2>&1 | head -n 1; done
  echo "expect asynchronous loading: $expect_async"
} | tee "$out/versions.txt"

rm -f "$src/direnv"
cat > "$src/direnv" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$DIRENV_SUITE_TRACE"
if [ "${1:-}" = export ]; then
  conf=${DIRENV_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/direnv}
  toml=$conf/direnv.toml
  if [ ! -f "$toml" ] && [ -f "$conf/config.toml" ]; then
    toml=$conf/config.toml
  fi
  # A DIRENV_CONFIG that does not exist, as in the special-vars test, stays
  # that way.  The default directory is made: direnv-test.fish sets
  # XDG_CONFIG_HOME without exporting it, so where the runner does not export
  # it (Darwin), direnv uses ~/.config/direnv once DIRENV_CONFIG is unset.
  if [ -z "${DIRENV_CONFIG:-}" ]; then
    mkdir -p "$conf"
  fi
  if [ -d "$conf" ] && ! grep -qs '^async' "$toml"; then
    {
      printf 'async = true\nasync_timeout = "%s"\n' "$DIRENV_SUITE_TIMEOUT"
      cat "$toml" 2> /dev/null || true
    } > "$toml.suite" && mv "$toml.suite" "$toml"
  fi
  shift
  exec "$DIRENV_SUITE_REAL" export "$@" --async
fi
exec "$DIRENV_SUITE_REAL" "$@"
EOF
chmod +x "$src/direnv"

export DIRENV_EXE_PATH=$src/direnv DIRENV_SUITE_REAL=$bin/direnv
export DIRENV_SUITE_TIMEOUT=60s XDG_CACHE_HOME=$cache

status=0
: > "$out/summary.tsv"
for shell in bash zsh fish; do
  export DIRENV_SUITE_TRACE=$out/trace-$shell.txt
  : > "$DIRENV_SUITE_TRACE"
  start=$(date +%s)
  if (cd "$src" && "$shell" "./test/direnv-test.$shell") > "$out/$shell.log" 2>&1; then
    result=pass
  else
    result=FAIL status=1
  fi
  seconds=$(($(date +%s) - start))
  exports=$(grep -c '^export' "$DIRENV_SUITE_TRACE")
  workers=$(grep -c '^async-load' "$DIRENV_SUITE_TRACE")
  jobs=$(find "$cache/direnv/async" -mindepth 1 -maxdepth 1 2> /dev/null | wc -l | tr -d ' ')
  if $expect_async && [ "$workers" -eq 0 ]; then
    result+=",no-workers" status=1
  fi
  if [ "$jobs" -ne 0 ]; then
    result+=",left-jobs" status=1
    ls -la "$cache/direnv/async" > "$out/left-jobs-$shell.txt"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$shell" "$result" "$exports" "$workers" "$jobs" "${seconds}s" \
    | tee -a "$out/summary.tsv"
done

# Workers are in sessions of their own, so look for them by their job
# directory, which only this run uses
sleep 1
if pgrep -fl "async-load $cache/" > "$out/left-workers.txt"; then
  echo "workers left running:" && cat "$out/left-workers.txt"
  status=1
fi
rm -f "$src/direnv"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### forced --async suites of $src"
    echo
    echo '| shell | result | exports | workers | job dirs left | time |'
    echo '| --- | --- | --- | --- | --- | --- |'
    awk -F '\t' '{printf "| %s | %s | %s | %s | %s | %s |\n", $1, $2, $3, $4, $5, $6}' "$out/summary.tsv"
  } >> "$GITHUB_STEP_SUMMARY"
fi
exit "$status"
