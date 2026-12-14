#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Measures servers through one Cloudflare quick tunnel to 127.0.0.1:8000,
# swapping the server behind it, and writes the results to OUT:
#
#   tunnel/run.sh BIN ROOT OUT SERVER...
#
# BIN holds the servers, as bench/servers.sh fetches them, and cloudflared.
# Each of ROUNDS (2) rounds starts every server in turn, in reverse order
# every other round, and measures through the tunnel: three downloads of the
# largest file with curl, then the small page and the largest file with wrk
# and 16 connections, each for DURATION (10s) after WARMUP (2s).  Every
# request carries its own query, so no cache in Cloudflare answers it.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
source "$here/../bench/servers.sh"
bin=$1 root=$2 out=$3
shift 3
servers=("$@")
rounds=${ROUNDS:-2} warmup=${WARMUP:-2s} duration=${DURATION:-10s} port=8000
mkdir --parents "$out/log" "$out/wrk"
tmp=$(mktemp --directory)
trap 'rm --recursive --force "$tmp"; kill "${cloudflared:-}" 2>/dev/null || true' EXIT

largest=$( (cd "$root" && find . -type f ! -path '*/.*' -printf '%s\t/%P\n') | sort --numeric-sort | tail --lines=1)
largest_path=$(jq --raw-input --raw-output 'split("/") | map(@uri) | join("/")' <<<"${largest#*$'\t'}")

"$bin/cloudflared" tunnel --no-autoupdate --url "http://127.0.0.1:$port" >"$out/log/cloudflared.log" 2>&1 &
cloudflared=$!
url=
for _ in $(seq 120); do
  url=$(grep --only-matching 'https://[-a-z0-9]*\.trycloudflare\.com' "$out/log/cloudflared.log" |
    grep --invert-match '^https://api\.' | head --lines=1 || true)
  [ -n "$url" ] && grep --quiet 'Registered tunnel connection' "$out/log/cloudflared.log" && break
  sleep 1
done
if [ -z "$url" ]; then
  echo "no tunnel; cloudflared logged:"
  cat "$out/log/cloudflared.log"
  exit 1
fi
echo "tunnel: $url"

# reach PATH: waits until PATH answers 200 through the tunnel
reach() {
  local code
  for _ in $(seq 90); do
    code=$(curl --silent --output /dev/null --max-time 10 --write-out '%{http_code}' "$url$1" || true)
    [ "$code" = 200 ] && return 0
    # A lookup made before the name existed stays cached otherwise
    sudo resolvectl flush-caches 2>/dev/null || true
    sleep 2
  done
  return 1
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

record() {
  jq --compact-output --arg server "$server" --argjson round "$round" --arg measure "$1" \
    '{server: $server, round: $round, measure: $measure} + .' | tee --append "$out/tunnel.jsonl"
}

# wrk_run MEASURE CONNECTIONS PATH
wrk_run() {
  local -a wrk=(wrk --threads 2 --connections "$2" --timeout 30s --script "$here/wrk.lua" "$url$3")
  OUT=/dev/null "${wrk[@]}" --duration "$warmup" >/dev/null 2>&1 || true
  rm --force "$tmp/wrk.json"
  OUT=$tmp/wrk.json "${wrk[@]}" --duration "$duration" >"$out/wrk/$server-$round-$1.txt" 2>&1 ||
    echo "wrk failed: $server $round $1"
  [ -s "$tmp/wrk.json" ] || echo '{"failed":true,"requests":0,"duration_us":1,"bytes":0}' >"$tmp/wrk.json"
  jq --compact-output '. + {rps: (.requests / .duration_us * 1e6), mbps: (.bytes / .duration_us),
    p50_ms: ((.p50_us // 0) / 1000), p99_ms: ((.p99_us // 0) / 1000)}' "$tmp/wrk.json" | record "$1"
}

reach /cdn-cgi/trace || true
curl --silent "$url/cdn-cgi/trace" | grep --extended-regexp '^(colo|http|tls|loc)=' | tee "$out/trace"

for round in $(seq "$rounds"); do
  order=("${servers[@]}")
  ((round % 2)) || mapfile -t order < <(printf '%s\n' "${servers[@]}" | tac)
  for server in "${order[@]}"; do
    command_for "$server" "$bin" "$root" "$port"
    "${cmd[@]}" >"$out/log/$server-$round.log" 2>&1 &
    pid=$!
    for _ in $(seq 3000); do
      curl --silent --output /dev/null --max-time 1 "http://127.0.0.1:$port/MutopiaProject/" && break
      sleep 0.1
    done
    if ! reach /MutopiaProject/; then
      echo "$server does not answer through the tunnel"
      stop
      continue
    fi
    for i in 1 2 3; do
      curl --silent --output /dev/null --max-time 120 \
        --write-out '%{http_code}\t%{size_download}\t%{speed_download}\t%{time_total}\t%header{cf-cache-status}\n' \
        "$url$largest_path?b=curl-$round-$i-$RANDOM" |
        jq --raw-input --compact-output 'split("\t") | {code: .[0], bytes: (.[1] | tonumber),
          mbps: (.[2] | tonumber / 1e6), seconds: (.[3] | tonumber), cache: .[4]}' | record curl
    done
    small=/MutopiaProject/index.html
    [ "$(curl --silent --output /dev/null --write-out '%{http_code}' "http://127.0.0.1:$port$small")" = 200 ] ||
      small=/MutopiaProject/
    wrk_run small 16 "$small"
    wrk_run largest 16 "$largest_path"
    stop
  done
done
