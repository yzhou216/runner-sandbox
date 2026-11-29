#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Waits for the workflow runs of a pushed commit and reports how they ended:
#
#   scripts/follow.sh [COMMIT]
#
# COMMIT defaults to HEAD.  The script asks every EVERY seconds (60 by
# default) for at most WAIT seconds (540 by default, which fits a command limit
# of ten minutes).  It exits 0 when every run succeeded, 1 after printing the
# end of each failed run's log (TAIL lines, 80 by default), 2 on an error, and
# 3 while runs are still going, so that running it again keeps waiting.
set -uo pipefail
repo=${RUNNER_SANDBOX_REPO:-$(gh api user -q .login)/runner-sandbox} || exit 2
case ${1:-} in
  [0-9a-f]*) [ ${#1} -eq 40 ] && sha=$1 ;;
esac
[ -n "${sha:-}" ] || sha=$(git rev-parse --verify "${1:-HEAD}^{commit}") || exit 2
every=${EVERY:-60} tail=${TAIL:-80} tab=$'\t' bom=$'\xef\xbb\xbf'
deadline=$(($(date +%s) + ${WAIT:-540}))

while :; do
  runs=$(gh run list -R "$repo" -c "$sha" --json databaseId,status,conclusion,workflowName \
    -q '.[] | "\(.databaseId) \(.status) \(.conclusion) \(.workflowName)"') || exit 2
  going=$(printf '%s\n' "$runs" | awk 'NF && $2 != "completed"' | wc -l)
  [ -n "$runs" ] && [ "$going" -eq 0 ] && break
  if [ "$(date +%s)" -ge "$deadline" ]; then
    # A push starts its runs within seconds, and [skip ci] starts none
    printf '%s\n' "${runs:-no run of ${sha:0:12} yet; was it pushed without [skip ci]?}"
    echo "still going: run $0 $sha to keep waiting"
    exit 3
  fi
  sleep "$every"
done

status=0
while read -r id _ conclusion name; do
  echo "$conclusion: $name, https://github.com/$repo/actions/runs/$id"
  if [ "$conclusion" != success ]; then
    status=1
    # Lines start with the job and the step, then a timestamp, which only
    # adds width, after a byte order mark on the first line of each step
    gh run view "$id" -R "$repo" --log-failed \
      | sed -E "s/$tab($bom)?[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z /$tab/" \
      | tail -n "$tail"
  fi
done <<< "$runs"
exit "$status"
