#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Runs the soak scenarios against a snapshot patched by soak/apply.sh and built
# into $CARGO_TARGET_DIR:
#
#   soak/run.sh soak <snapshot> <out>     scale, bandwidth, and churn
#   soak/run.sh longrun <snapshot> <out>  steady clients past the tick wrap
#   soak/run.sh lines <snapshot> <out>    clients that clear lines
#   soak/run.sh growth <snapshot> <out>   memory growth and a heap profile
#
# Each scenario starts a fresh server, samples it with soak/sample.py, and
# drives it with loadgen processes.  The server runs on CPUs 0 and 1 and the
# load generators on the rest, when the runner has at least four.  Timings can
# be shortened for a trial run with SCALE_SECONDS, CHURN_SECONDS,
# LONGRUN_SECONDS, LINES_SECONDS, GROWTH_SECONDS, and HEAP_SECONDS.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
suite=${1:?usage: soak/run.sh soak|longrun|lines|growth <snapshot> <out>}
snapshot=$(realpath "${2:?missing snapshot}")
out=$(realpath -m "${3:?missing output directory}")
target=${CARGO_TARGET_DIR:?set CARGO_TARGET_DIR}
loadgen=$target/debug/loadgen
mkdir -p "$out"
export NO_COLOR=1
RANDOM=272
failures=0

ncpu=$(nproc)
if ((ncpu >= 4)); then
  server_cpus=0,1
  load_cpus=2-$((ncpu - 1))
else
  server_cpus=
  load_cpus=
fi

log() {
  echo "$(date -u +%FT%T.%3NZ) $*" | tee -a "$out/timeline.txt"
}

# Record a phase of a scenario with the wall-clock time
phase() {
  echo "$2 $(date +%s.%N)" >>"$1/phases.txt"
}

pinned() {
  local cpus=$1
  shift
  if [ -n "$cpus" ]; then
    exec taskset -c "$cpus" "$@"
  else
    exec "$@"
  fi
}

# start_server <binary> <port> <dir> <cpus>: sets server_pid and sampler_pid
start_server() {
  local bin=$1 port=$2 dir=$3 cpus=$4
  mkdir -p "$dir"
  sed -E "s/\"server_port\" *: *[0-9]+/\"server_port\":$port/" \
    "$snapshot/server/config.json" >"$dir/config.json"
  (cd "$snapshot/server" && pinned "$cpus" "$bin" --config "$dir/config.json") \
    >"$dir/server.out" 2>"$dir/server.err" &
  server_pid=$!
  phase "$dir" server_start
  local i
  for i in $(seq 200); do
    if ss -ltnH "( sport = :$port )" | grep -q .; then
      break
    fi
    if ! kill -0 "$server_pid" 2>/dev/null; then
      log "server on port $port exited during startup"
      break
    fi
    sleep 0.1
  done
  python3 -I "$here/sample.py" --pid "$server_pid" --port "$port" --out "$dir/sample.csv" &
  sampler_pid=$!
  log "server $bin on port $port: pid $server_pid, sampler $sampler_pid"
}

# stop_server <dir> <server pid> <sampler pid>: counts a failure if the server
# had already exited
stop_server() {
  local dir=$1 pid=$2 sampler=$3 status=0
  if kill -0 "$pid" 2>/dev/null; then
    kill -TERM "$pid"
    wait "$pid" || status=$?
    log "server $pid stopped, status $status"
    echo "stopped $status" >"$dir/server.status"
  else
    wait "$pid" || status=$?
    log "server $pid had exited, status $status"
    echo "exited $status" >"$dir/server.status"
    failures=$((failures + 1))
  fi
  phase "$dir" server_stop
  wait "$sampler" || true
}

# start_loadgen <dir> <name> <loadgen arguments>: appends to lg_pids
start_loadgen() {
  local dir=$1 name=$2
  shift 2
  (pinned "$load_cpus" "$loadgen" --label "$name" \
    --csv "$dir/lg-$name.csv" --events "$dir/ev-$name.csv" --summary "$dir/cl-$name.csv" \
    "$@") >"$dir/lg-$name.log" 2>&1 &
  lg_pids+=($!)
}

wait_loadgens() {
  local pid
  for pid in "${lg_pids[@]}"; do
    wait "$pid" || log "loadgen $pid exited with status $?"
  done
  lg_pids=()
}

# load <name> <binary> <clients> <seconds> <loadgen arguments>: one server and
# clients in processes of up to 25
load() {
  local name=$1 bin=$2 n=$3 secs=$4
  shift 4
  local dir=$out/$name
  log "scenario $name: $n clients for $secs s"
  start_server "$bin" 1337 "$dir" "$server_cpus"
  sleep 3
  phase "$dir" load_start
  lg_pids=()
  local i
  for ((i = 0; i < n; i += 25)); do
    start_loadgen "$dir" "p$i" --clients $((n - i < 25 ? n - i : 25)) \
      --duration "$secs" --seed $((i + 1)) "$@"
  done
  if ((n == 0)); then
    sleep "$secs"
  fi
  wait_loadgens
  phase "$dir" load_end
  sleep 3
  stop_server "$dir" "$server_pid" "$sampler_pid"
}

churn() {
  local secs=${CHURN_SECONDS:-600}
  local dir=$out/churn-debug
  log "scenario churn: $secs s"
  start_server "$target/debug/server" 1337 "$dir" "$server_cpus"
  sleep 3
  phase "$dir" load_start
  lg_pids=()
  start_loadgen "$dir" steady --clients 12 --duration "$secs" --seed 11
  start_loadgen "$dir" clean --clients 3 --exit clean --min-life 5 --max-life 25 \
    --duration "$secs" --seed 12
  start_loadgen "$dir" silent --clients 5 --exit silent --min-life 5 --max-life 25 \
    --duration "$secs" --seed 13
  # Killed clients: a process of two, killed after 5 to 20 s, again and again
  local end=$((SECONDS + secs)) k=0 life pid
  while ((SECONDS + 6 < end)); do
    life=$((5 + RANDOM % 16))
    ((SECONDS + life <= end)) || life=$((end - SECONDS))
    (pinned "$load_cpus" "$loadgen" --label "killed-$k" --clients 2 --duration 3600 \
      --ramp 0.5 --seed $((100 + k)) --server 127.0.0.1:1337 \
      --events "$dir/ev-killed-$k.csv" --summary "$dir/cl-killed-$k.csv") \
      >"$dir/lg-killed-$k.log" 2>&1 &
    pid=$!
    sleep "$life"
    kill -KILL "$pid"
    wait "$pid" || true
    echo "killed-$k $(date +%s.%N) $life" >>"$dir/kills.txt"
    k=$((k + 1))
    sleep 1
  done
  wait_loadgens
  phase "$dir" load_end
  # Let the server clean up after the last clients
  sleep 20
  phase "$dir" drained
  stop_server "$dir" "$server_pid" "$sampler_pid"
}

# Two steady clients and three slots whose clients never send a heartbeat
noheartbeat() {
  local secs=${SCALE_SECONDS:-60}
  local dir=$out/noheartbeat-debug-n5
  log "scenario noheartbeat: $secs s"
  start_server "$target/debug/server" 1337 "$dir" "$server_cpus"
  sleep 3
  phase "$dir" load_start
  lg_pids=()
  start_loadgen "$dir" steady --clients 2 --duration "$secs" --seed 21
  start_loadgen "$dir" mute --clients 3 --exit silent --min-life 0 --max-life 0 \
    --stale-wait 12 --duration "$secs" --seed 22
  wait_loadgens
  phase "$dir" load_end
  sleep 3
  stop_server "$dir" "$server_pid" "$sampler_pid"
}

# One stacking client against the debug server under heaptrack.  The
# diagnostics make the server exit by itself after SOAK_EXIT_AFTER_S, so
# heaptrack sees a normal exit and reports what was still allocated.
heap() {
  local secs=${HEAP_SECONDS:-60} dir=$out/heaptrack-debug-n1
  if ! command -v heaptrack >/dev/null; then
    log "heaptrack is not installed, skipping"
    return 0
  fi
  log "scenario heaptrack: $secs s"
  mkdir -p "$dir"
  sed -E 's/"server_port" *: *[0-9]+/"server_port":1337/' \
    "$snapshot/server/config.json" >"$dir/config.json"
  (cd "$snapshot/server" && export SOAK_EXIT_AFTER_S=$((secs + 15)) &&
    pinned "$server_cpus" heaptrack -o "$dir/server" "$target/debug/server" --config "$dir/config.json") \
    >"$dir/server.out" 2>"$dir/server.err" &
  local wrapper=$! i
  (sleep $((secs + 120)) && kill -KILL "$wrapper") 2>/dev/null &
  local watchdog=$!
  for i in $(seq 300); do
    if ss -ltnH "( sport = :1337 )" | grep -q .; then
      break
    fi
    sleep 0.1
  done
  phase "$dir" load_start
  lg_pids=()
  start_loadgen "$dir" p0 --clients 1 --duration "$secs" --seed 31 --play stack
  wait_loadgens
  phase "$dir" load_end
  wait "$wrapper" || log "heaptrack exited with status $?"
  kill "$watchdog" 2>/dev/null || true
  local trace
  trace=$(ls "$dir"/server*.zst "$dir"/server*.gz 2>/dev/null | head -n 1 || true)
  if [ -n "$trace" ]; then
    heaptrack_print --file "$trace" --print-peaks 1 --print-allocators 0 \
      --print-temporary 0 --print-leaks 1 --peak-limit 6 --sub-peak-limit 6 \
      >"$dir/heaptrack.txt" 2>&1 || log "heaptrack_print exited with status $?"
    rm -f "$trace"
  else
    log "heaptrack wrote no trace"
  fi
}

soak() {
  local secs=${SCALE_SECONDS:-60} profile n
  for profile in debug release; do
    for n in 0 1 10 50 100; do
      load "scale-$profile-n$n" "$target/$profile/server" "$n" "$secs"
    done
  done
  load bandwidth-debug-n10 "$target/debug/server" 10 "$secs" --passive 0.5
  # The same ten clients with the server's frame rate capped by the
  # diagnostics, to show that the memory grows with frames, not with time
  export SOAK_FRAME_WAIT_US
  for SOAK_FRAME_WAIT_US in 1000 15625; do
    load "framecap${SOAK_FRAME_WAIT_US}us-debug-n10" "$target/debug/server" 10 "$secs"
  done
  unset SOAK_FRAME_WAIT_US
  noheartbeat
  churn
}

# Memory growth with one and five clients whose games do not end, since the
# server frees what a client used when its game ends, and a heap profile
growth() {
  local secs=${GROWTH_SECONDS:-120} profile n
  for profile in debug release; do
    for n in 1 5; do
      load "growth-$profile-n$n" "$target/$profile/server" "$n" "$secs" --play stack
    done
  done
  heap
}

longrun() {
  local secs=${LONGRUN_SECONDS:-2150}
  local -A pids samplers dirs ports alive died_at
  local profile cpu=0 port=1337
  lg_pids=()
  for profile in debug release; do
    dirs[$profile]=$out/longrun-$profile
    ports[$profile]=$port
    local cpus=
    if [ -n "$server_cpus" ]; then
      cpus=$cpu
    fi
    start_server "$target/$profile/server" "$port" "${dirs[$profile]}" "$cpus"
    pids[$profile]=$server_pid
    samplers[$profile]=$sampler_pid
    alive[$profile]=1
    port=$((port + 1))
    cpu=$((cpu + 1))
  done
  sleep 3
  local -A lg
  for profile in debug release; do
    phase "${dirs[$profile]}" load_start
    start_loadgen "${dirs[$profile]}" "steady" --clients 5 --play stack \
      --duration "$secs" --server "127.0.0.1:${ports[$profile]}" --seed 7
    lg[$profile]=${lg_pids[-1]}
  done
  local end=$((SECONDS + secs)) status
  while ((SECONDS < end)); do
    sleep 5
    for profile in debug release; do
      if ((alive[$profile])) && ! kill -0 "${pids[$profile]}" 2>/dev/null; then
        status=0
        wait "${pids[$profile]}" || status=$?
        alive[$profile]=0
        died_at[$profile]=$SECONDS
        phase "${dirs[$profile]}" server_exit
        echo "exited $status" >"${dirs[$profile]}/server.status"
        log "longrun $profile: server exited with status $status"
        failures=$((failures + 1))
      fi
      # Stop the clients of a dead server after they have tried for a while
      if ((!alive[$profile])) && [ -n "${lg[$profile]}" ] &&
        ((SECONDS - died_at[$profile] >= 15)); then
        kill -TERM "${lg[$profile]}" 2>/dev/null || true
        lg[$profile]=
      fi
    done
    if ((!alive[debug] && !alive[release])); then
      log "longrun: both servers exited"
      break
    fi
  done
  for profile in debug release; do
    if [ -n "${lg[$profile]}" ]; then
      kill -TERM "${lg[$profile]}" 2>/dev/null || true
    fi
  done
  wait_loadgens
  for profile in debug release; do
    phase "${dirs[$profile]}" load_end
    if ((alive[$profile])); then
      stop_server "${dirs[$profile]}" "${pids[$profile]}" "${samplers[$profile]}"
      log "longrun $profile: server ran for the whole $secs s"
    else
      wait "${samplers[$profile]}" || true
    fi
  done
}

# Clients that stack their pieces and clear lines, with the server counting
# the lines cleared and the writes to existing blocks, to compare what the
# server replicates after a line clear
lines() {
  local secs=${LINES_SECONDS:-180}
  export SOAK_BLOCKS=1
  load lines-debug-n10 "$target/debug/server" 10 "$secs" --play stack
  unset SOAK_BLOCKS
}

log "suite $suite on $snapshot, $ncpu CPUs, server on '${server_cpus:-any}', load on '${load_cpus:-any}'"
case $suite in
  soak) soak ;;
  longrun) longrun ;;
  lines) lines ;;
  growth) growth ;;
  *)
    echo "unknown suite $suite" >&2
    exit 2
    ;;
esac
log "suite $suite done with $failures failures"
exit $((failures > 0))
