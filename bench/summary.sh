#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Prints Markdown tables of the results that bench/run.sh wrote to each DIR:
# per server and runner, the median over the rounds and the spread of the
# rounds, (largest - smallest) / median.
#
#   bench/summary.sh DIR...
set -euo pipefail
bench=() servers=()
for dir in "$@"; do
  bench+=("$dir/bench.jsonl")
  servers+=("$dir/servers.jsonl")
done

defs='
  def median: sort | if length == 0 then null
    elif length % 2 == 1 then .[length / 2 | floor]
    else (.[length / 2 - 1] + .[length / 2]) / 2 end;
  def fixed($n): if . == null then "" else
    (. * pow(10; $n) | round) as $i
    | ($i | tostring) as $s
    | if $n == 0 then $s
      else ($s | length) as $l
        | if $l <= $n then "0." + ("0" * ($n - $l)) + $s
          else $s[:$l - $n] + "." + $s[$l - $n:] end end end;
'

jq --slurp --raw-output "$defs"'
  def spread: if length == 0 or median == 0 then null
    else (max - min) / median * 100 | round | "\(.)%" end;
  (map(.runner) | unique) as $runners
  | group_by(.workload)
  | map(
      .[0].workload as $workload
      | (if $workload == "largest" then "mbps" else "rps" end) as $key
      | "### \($workload)\n",
        "| Server | " + ($runners | map(
          if $key == "mbps" then "\(.) MB/s | spread | server CPU"
          else "\(.) req/s | p50 ms | p99 ms | spread | server CPU" end) | join(" | ")) + " |",
        "|---|" + ($runners | map(if $key == "mbps" then "---|---|---|" else "---|---|---|---|---|" end) | join("")),
        (group_by(.server)
          | map(. as $rows | {
              server: .[0].server,
              cells: ($runners | map(. as $r | [$rows[] | select(.runner == $r)] | {
                value: (map(.[$key]) | median),
                spread: (map(.[$key]) | spread),
                p50: (map(.p50_ms) | median),
                p99: (map(.p99_ms) | median),
                cpu: (map(.server_cpu_s / (.duration_us / 1e6)) | median),
                errors: (map(.status_errors + .read_errors + .connect_errors + .write_errors + .timeouts) | add)
              }))
            })
          | sort_by(-(.cells | map(.value // 0) | add))
          | .[]
          | "| \(.server) | " + (.cells | map(
              if $key == "mbps" then "\(.value | fixed(0)) | \(.spread) | \(.cpu | fixed(2))"
              else "\(.value | fixed(0))\(if .errors > 0 then " (\(.errors) errors)" else "" end) | \(.p50 | fixed(2)) | \(.p99 | fixed(2)) | \(.spread) | \(.cpu | fixed(2))" end)
              | join(" | ")) + " |"),
        ""
    )
  | .[]
' "${bench[@]}"

jq --slurp --raw-output "$defs"'
  (map(.runner) | unique) as $runners
  | "### Start-up and memory\n",
    "| Server | " + ($runners | map("\(.) start-up s | peak RSS MB") | join(" | ")) + " | threads | log bytes |",
    "|---|" + ($runners | map("---|---|") | join("")) + "---|---|",
    (group_by(.server) | .[] | . as $rows
      | "| \(.[0].server) | "
        + ($runners | map(. as $r | [$rows[] | select(.runner == $r and .started)]
          | if length == 0 then "did not start | "
            else "\(map(.startup_s) | median | fixed(2)) | \(map(.peak_rss_mb) | median | fixed(0))" end)
          | join(" | "))
        + " | \(map(.threads // empty) | max) | \(map(.log_bytes // empty) | max) |")
' "${servers[@]}"
