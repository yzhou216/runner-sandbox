#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Prints the URL of the web preview that a run of a pushed commit serves, as
# templates/web-preview.yml uploads it in the artifact preview-url:
#
#   scripts/preview-url.sh [COMMIT]
#
# COMMIT defaults to HEAD.  It checks every EVERY seconds (default 20) for up
# to WAIT seconds (default 540, under a ten-minute command limit).  It exits 0
# after printing the URL, 1 when every run of the commit ended without one, 2
# on an error, and 3 while the preview is still starting, so running it again
# keeps waiting.
set -uo pipefail
repo=${RUNNER_SANDBOX_REPO:-$(gh api user --jq .login)/runner-sandbox} || exit 2
sha=$(git rev-parse --verify "${1:-HEAD}^{commit}") || exit 2
every=${EVERY:-20}
deadline=$(($(date +%s) + ${WAIT:-540}))
# BSD mktemp has no long options
dir=$(mktemp -d) || exit 2
trap 'rm -rf "$dir"' EXIT

while :; do
  runs=$(gh run list --repo "$repo" --commit "$sha" --json databaseId,status \
    --jq '.[] | "\(.databaseId) \(.status)"') || exit 2
  going=0
  while read -r id status; do
    [ -n "$id" ] || continue
    [ "$status" = completed ] || going=$((going + 1))
    # The artifact appears while the run is still going
    if gh run download "$id" --repo "$repo" --name preview-url --dir "$dir/$id" \
      >/dev/null 2>&1; then
      cat "$dir/$id/url.txt"
      exit 0
    fi
  done <<< "$runs"
  if [ -n "$runs" ] && [ "$going" -eq 0 ]; then
    echo "every run of ${sha:0:12} ended without a preview; see scripts/follow.sh $sha" >&2
    exit 1
  fi
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "still starting: run $0 $sha to keep waiting" >&2
    exit 3
  fi
  sleep "$every"
done
