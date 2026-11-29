#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Lists the session branches of the sandbox, newest first, with the date of
# their last commit and the first heading of their README.md:
#
#   scripts/sessions.sh [WORD]...
#
# Given words, it keeps only the branches whose name or README.md holds every
# one of them, in any case.
set -euo pipefail
repo=${RUNNER_SANDBOX_REPO:-$(gh api user -q .login)/runner-sandbox}

# Date, branch, heading, and the whole README.md on one line, tab-separated.
# The dollar signs belong to GraphQL and jq, not to the shell.
# shellcheck disable=SC2016
list=$(gh api graphql --paginate -F owner="${repo%/*}" -F name="${repo#*/}" -f query='
  query($owner: String!, $name: String!, $endCursor: String) {
    repository(owner: $owner, name: $name) {
      refs(refPrefix: "refs/heads/", first: 100, after: $endCursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          name
          target {
            ... on Commit {
              committedDate
              file(path: "README.md") { object { ... on Blob { text } } }
            }
          }
        }
      }
    }
  }' -q '.data.repository.refs.nodes[] | select(.name | contains("/"))
    | (.target.file.object.text // "") as $text
    | ($text | split("\n") | map(select(startswith("# "))) | .[0] // "# " | .[2:]) as $heading
    | "\(.target.committedDate[:10])\t\(.name)\t\($heading)\t\($text | gsub("[\t\n]"; " "))"')

for word in "$@"; do
  list=$(printf '%s\n' "$list" | grep -i -F -- "$word" || true)
done
printf '%s\n' "$list" | sort -r | awk -F '\t' 'NF { printf "%s  %-36s  %s\n", $1, $2, $3 }'
