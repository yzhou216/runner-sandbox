#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Records the memory and disk use of the job every 30 seconds into
# $RUNNER_TEMP/monitor.log, and every 5 minutes copies the peaks and the end of
# that log into the check run $1 of the commit $GITHUB_SHA, through the API
# with $GH_TOKEN.  A RISE job runs in a Kubernetes pod of the BestEffort class
# whose container cgroup has memory.oom.group set, so when the kernel kills a
# process of the job for lack of memory, or the kubelet evicts the pod, the
# runner dies with it and leaves no log; the check run keeps the last copy.
# Start it in the background, where it runs until the job ends, and run
# "monitor.sh --finish" at the end of the job to complete the check run.
set -uo pipefail
name=$1
log=$RUNNER_TEMP/monitor.log
api=$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/check-runs
cg=/sys/fs/cgroup$(sed -n 's/^0:://p' /proc/self/cgroup)

idfile=$RUNNER_TEMP/monitor-check-run

call() {
  curl -sS -X "$1" -H "Authorization: Bearer $GH_TOKEN" \
    -H 'Accept: application/vnd.github+json' "$2" -d "$3"
}

if [ "$name" = --finish ]; then
  [ -s "$idfile" ] || exit 0
  call PATCH "$api/$(cat "$idfile")" "{\"status\":\"completed\",\"conclusion\":\"neutral\"}" > /dev/null
  exit 0
fi

id=$(call POST "$api" "{\"name\":\"$name\",\"head_sha\":\"$GITHUB_SHA\",\"status\":\"in_progress\"}" |
  grep -o '"id": *[0-9]*' | head -n 1 | tr -dc 0-9)
echo "$id" > "$idfile"
echo "check run $name: ${id:-not created}"

peak_used=0 low_avail=999999 low_disk=999999 n=0
while :; do
  avail=$(awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo)
  used=$(($(cat "$cg/memory.current") / 1048576))
  kills=$(awk '/^oom_kill / { print $2 }' "$cg/memory.events")
  disk=$(df -BG --output=avail / | tail -n 1 | tr -dc 0-9)
  top=$(ps -eo rss=,comm= --sort=-rss | head -n 4 | awk '{ printf "%s:%dM ", $2, $1 / 1024 }')
  [ "$used" -le "$peak_used" ] || peak_used=$used
  [ "$avail" -ge "$low_avail" ] || low_avail=$avail
  [ "$disk" -ge "$low_disk" ] || low_disk=$disk
  echo "$(date -u +%T) avail ${avail}M job ${used}M oom_kill $kills disk ${disk}G top $top" >> "$log"
  if [ -n "$id" ] && [ $((n % 10)) -eq 0 ]; then
    # Only characters that need no escaping in JSON
    text=$(tail -n 120 "$log" | tr -cd 'A-Za-z0-9 .:_/+\n-' | sed 's/$/\\n/' | tr -d '\n')
    summary="peak job memory ${peak_used}M, lowest MemAvailable ${low_avail}M, lowest free disk ${low_disk}G, oom_kill $kills, at $(date -u +%T)"
    call PATCH "$api/$id" "{\"output\":{\"title\":\"memory and disk\",\"summary\":\"$summary\",\"text\":\"$text\"}}" > /dev/null
  fi
  n=$((n + 1))
  sleep 30
done
