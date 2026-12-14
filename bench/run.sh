#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Benchmarks the servers fetched into BIN serving ROOT, whose parent directory
# holds canary.txt, and writes the results to OUT:
#
#   bench/run.sh BIN ROOT OUT [SERVER...]
#
# Each round starts every server in turn, in a different order each round,
# and runs three workloads against it with wrk: one small page, FILES
# distinct files chosen at random, and the largest file.  The first round
# also checks paths, content types, and every chosen file.  ROUNDS (3),
# FILES (4000), WARMUP (2s), DURATION (10s), and START_LIMIT (300, in
# seconds) set the sizes, and RUNNER names the machine in the results.  A
# server that does not start is left out of later rounds.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
source "$here/servers.sh"
bin=$1 root=$2 out=$3
shift 3
(($#)) && servers=("$@")
rounds=${ROUNDS:-3} count=${FILES:-4000} warmup=${WARMUP:-2s} duration=${DURATION:-10s}
start_limit=${START_LIMIT:-300}
runner=${RUNNER:-$(hostname)}
mkdir --parents "$out/log" "$out/wrk"
tmp=$(mktemp --directory)
trap 'rm --recursive --force "$tmp"' EXIT

# The server gets half of the cores and wrk the other half, siblings of one
# core kept together
mapfile -t groups < <(sort --unique /sys/devices/system/cpu/cpu*/topology/thread_siblings_list)
if ((${#groups[@]} >= 2)); then
  half=$((${#groups[@]} / 2))
  wrk_cpus=$(IFS=,; echo "${groups[*]:0:half}")
  server_cpus=$(IFS=,; echo "${groups[*]:half}")
else
  wrk_cpus=0 server_cpus=1-$(($(nproc) - 1))
fi
echo "wrk on CPUs $wrk_cpus, servers on CPUs $server_cpus" | tee "$out/cpus"
tick=$(getconf CLK_TCK)

# Same random choice of files on every machine
seed() {
  openssl enc -aes-256-ctr -pass pass:"$1" -nosalt </dev/zero 2>/dev/null
}
(cd "$root" && find . -type f ! -path '*/.*' -printf '/%P\t%s\n') | sort |
  shuf --head-count="$count" --random-source=<(seed files) >"$out/files.tsv"
# A page in index.html is requested as its directory, as links on the site
# do: www answers 301 for any path ending in /index.html
cut --fields=1 "$out/files.tsv" | sed 's|/index\.html$|/|' |
  jq --raw-input --raw-output 'split("/") | map(@uri) | join("/")' >"$out/paths"
largest=$( (cd "$root" && find . -type f ! -path '*/.*' -printf '%s\t/%P\n') | sort --numeric-sort | tail --lines=1)
largest_path=$(jq --raw-input --raw-output 'split("/") | map(@uri) | join("/")' <<<"${largest#*$'\t'}")
awk -F '\t' -v size="${largest%%$'\t'*}" -v path="$largest_path" '{ n++; bytes += $2 }
  END { printf "%d files, %.1f MB in all; largest file %s, %d bytes\n", n, bytes / 1e6, path, size }' \
  "$out/files.tsv" | tee "$out/workloads"

# CPU time of a process in clock ticks, 0 once it is gone
cpu_ticks() {
  awk '{ print $14 + $15 }' "/proc/$1/stat" 2>/dev/null || echo 0
}

# status_field NAME: a field of the server's /proc status, null once it is gone
status_field() {
  awk -v name="$1:" '$1 == name { print $2 }' "/proc/$pid/status" 2>/dev/null | grep . || echo null
}

# wrk_run WORKLOAD CONNECTIONS PATH [PATHS FILE]: runs wrk against the server
# on $port and appends a line of results to bench.jsonl
wrk_run() {
  local workload=$1 connections=$2 path=$3 paths=${4:-} name=$server-$round-$1 before after
  local url=http://127.0.0.1:$port$path
  local -a env=(OUT="$tmp/wrk.json")
  [ -n "$paths" ] && env+=(PATHS="$paths")
  local -a wrk=(taskset --cpu-list "$wrk_cpus" wrk --threads 2 --connections "$connections"
    --timeout 10s --script "$here/wrk.lua" "$url")
  env "${env[@]}" "${wrk[@]}" --duration "$warmup" >/dev/null 2>&1 || true
  rm --force "$tmp/wrk.json"
  before=$(cpu_ticks "$pid")
  TIMEFORMAT='%U %S'
  { time env "${env[@]}" "${wrk[@]}" --duration "$duration" >"$out/wrk/$name.txt" 2>&1; } 2>"$tmp/time" ||
    echo "wrk failed: $name"
  after=$(cpu_ticks "$pid")
  [ -s "$tmp/wrk.json" ] ||
    echo '{"failed":true,"requests":0,"duration_us":1,"bytes":0,"p50_us":null,"p99_us":null}' >"$tmp/wrk.json"
  jq --compact-output --arg runner "$runner" --argjson round "$round" --arg server "$server" \
    --arg workload "$workload" --arg path "$path" --argjson connections "$connections" \
    --argjson server_cpu "$(((after - before) * 1000 / tick))" \
    --argjson wrk_cpu "$(awk '{ printf "%d", ($1 + $2) * 1000 }' "$tmp/time")" '
      . + {runner: $runner, round: $round, server: $server, workload: $workload,
        path: (if $workload == "files" then null else $path end), connections: $connections,
        rps: (.requests / .duration_us * 1e6),
        mbps: (.bytes / .duration_us),
        p50_ms: (.p50_us // null | if . then . / 1000 else null end),
        p99_ms: (.p99_us // null | if . then . / 1000 else null end),
        server_cpu_s: ($server_cpu / 1000), wrk_cpu_s: ($wrk_cpu / 1000)}' \
    "$tmp/wrk.json" | tee --append "$out/bench.jsonl"
}

# Fetches every chosen file once over one connection and compares the sizes
fetch_all() {
  awk -F '\t' -v base="http://127.0.0.1:$port" '
    { print "url = \"" base $1 "\""; print "output = \"/dev/null\"" }' "$out/paths" >"$tmp/curl.conf"
  curl --silent --globoff --path-as-is --config "$tmp/curl.conf" \
    --write-out '%{http_code}\t%{size_download}\n' >"$tmp/fetched"
  paste "$tmp/fetched" <(cut --fields=2 "$out/files.tsv") |
    awk -F '\t' '{ n[$1]++; if ($1 == 200 && $2 != $3) bad++ }
      END {
        for (c in n) { printf "%s%s %d", sep, c, n[c]; sep = ", " }
        printf "; %d with the wrong size\n", bad
        exit !(length(n) == 1 && n[200] == NR && !bad)
      }'
}

stop() {
  kill -TERM "$pid" 2>/dev/null || true
  for _ in $(seq 30); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  kill -KILL "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

# Next port that nothing listens on
next_port() {
  port=$((port + 1))
  while (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; do
    port=$((port + 1))
  done
}

port=8100
declare -A failed=()
for round in $(seq "$rounds"); do
  case $round in
    1) order=("${servers[@]}") ;;
    2) mapfile -t order < <(printf '%s\n' "${servers[@]}" | tac) ;;
    *) mapfile -t order < <(printf '%s\n' "${servers[@]}" | shuf --random-source=<(seed "round$round")) ;;
  esac
  echo "round $round: ${order[*]}"
  for server in "${order[@]}"; do
    [ -z "${failed[$server]:-}" ] || continue
    next_port
    command_for "$server" "$bin" "$root" "$port"
    log=$out/log/$server-$round.log
    start=$(date +%s%N)
    taskset --cpu-list "$server_cpus" "${cmd[@]}" >"$log" 2>&1 &
    pid=$!
    up=true
    until curl --silent --output /dev/null --max-time 1 "http://127.0.0.1:$port/MutopiaProject/index.html"; do
      state=$(awk '{ print $3 }' "/proc/$pid/stat" 2>/dev/null || echo gone)
      if [[ $state == @(Z|gone) ]] || (($(date +%s%N) - start > start_limit * 10 ** 9)); then
        up=false
        break
      fi
      sleep 0.01
    done
    startup_ms=$((($(date +%s%N) - start) / 10 ** 6))
    state=$(awk '{ print $3 }' "/proc/$pid/stat" 2>/dev/null || echo gone)
    [[ $state != @(Z|gone) ]] || up=false
    if ! $up; then
      failed[$server]=1
      echo "$server did not start; its log ends with:"
      tail --lines=20 "$log"
      stop
      jq --null-input --compact-output --arg runner "$runner" --argjson round "$round" \
        --arg server "$server" '{runner: $runner, round: $round, server: $server, started: false}' |
        tee --append "$out/servers.jsonl"
      continue
    fi
    if ((round == 1)); then
      "$here/check.sh" "http://127.0.0.1:$port" "$root" | tee "$out/check-$server.tsv"
      printf 'all-files\t%s\t%s\n' \
        "$(fetch_all >"$tmp/all" && echo pass || echo fail)" "$(cat "$tmp/all")" |
        tee --append "$out/check-$server.tsv"
    fi
    # A server that redirects index.html to its directory gets the directory
    small=/MutopiaProject/index.html
    [ "$(curl --silent --output /dev/null --write-out '%{http_code}' "http://127.0.0.1:$port$small")" = 200 ] ||
      small=/MutopiaProject/
    wrk_run small 64 "$small"
    wrk_run files 64 / "$out/paths"
    wrk_run largest 16 "$largest_path"
    jq --null-input --compact-output --arg runner "$runner" --argjson round "$round" \
      --arg server "$server" --argjson startup_ms "$startup_ms" \
      --argjson rss_kb "$(status_field VmHWM)" --argjson threads "$(status_field Threads)" \
      --argjson log_bytes "$(stat --format=%s "$log")" '
        {runner: $runner, round: $round, server: $server, started: true,
          startup_s: ($startup_ms / 1000), peak_rss_mb: ($rss_kb | if . then . / 1024 else null end),
          threads: $threads, log_bytes: $log_bytes}' |
      tee --append "$out/servers.jsonl"
    stop
  done
done
