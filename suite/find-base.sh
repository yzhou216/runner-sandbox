#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Finds the upstream commit that a snapshot of direnv is based on:
#
#   suite/find-base.sh SNAPSHOT_DIR OUT_DIR [PINNED_SHA]
#
# SNAPSHOT_DIR is a directory committed in this repository.  Its tree is
# compared, file by file, with each of the last 300 commits of
# direnv/direnv, and the commit with the fewest differing files wins.  Among
# commits that tie, the one with the fewest differing lines in those files
# wins, and then the newest.  A non-empty PINNED_SHA skips the search.  The
# result goes to OUT_DIR/base.txt, and to GITHUB_OUTPUT as sha=<full sha>.
set -euo pipefail
src=$1 out=$2 pin=${3:-}
upstream=${UPSTREAM_URL:-https://github.com/direnv/direnv}
mkdir -p "$out"
work=$(mktemp -d)

git clone -q --bare --filter=blob:none "$upstream" "$work/up.git"
git ls-tree -r --format='%(objectname) %(path)' "HEAD:$src" | sort > "$work/snapshot"

differing() {
  git -C "$work/up.git" ls-tree -r --format='%(objectname) %(path)' "$1" \
    | sort | comm -3 "$work/snapshot" - | sed 's/^\t//' | awk '{print $2}' | sort -u
}

if [ -n "$pin" ]; then
  best=$(git -C "$work/up.git" rev-parse --verify "$pin^{commit}")
  how="pinned"
else
  how="closest of the last 300 commits"
  best='' least=''
  while read -r commit; do
    n=$(differing "$commit" | wc -l)
    printf '%s %s\n' "$n" "$commit" >> "$work/scores"
    if [ -z "$least" ] || [ "$n" -lt "$least" ]; then
      best=$commit least=$n
    fi
  done < <(git -C "$work/up.git" rev-list -n 300 HEAD)

  # Break a tie by the lines that differ, newest first
  ties=$(awk -v n="$least" '$1 == n {print $2}' "$work/scores")
  if [ "$(wc -l <<< "$ties")" -gt 1 ]; then
    how+=", tie broken by differing lines"
    fewest=''
    while read -r commit; do
      lines=0
      while read -r path; do
        old=$(git -C "$work/up.git" show "$commit:$path" 2> /dev/null || true)
        new=$(cat "$src/$path" 2> /dev/null || true)
        # diff exits 1 on a difference, and grep -c on no match
        n=$({ diff <(printf '%s\n' "$old") <(printf '%s\n' "$new") || true; } | grep -c '^[<>]' || true)
        lines=$((lines + n))
      done < <(differing "$commit")
      printf '%s %s %s lines\n' "$least" "$commit" "$lines" >> "$work/ties"
      if [ -z "$fewest" ] || [ "$lines" -lt "$fewest" ]; then
        best=$commit fewest=$lines
      fi
    done <<< "$ties"
  fi
fi

{
  echo "base: $best ($how)"
  git -C "$work/up.git" log -1 --format='subject: %s%ndate: %cI' "$best"
  echo
  echo "files that differ between $src and the base:"
  # Only in the snapshot, only upstream, or changed
  differing "$best" | while read -r path; do
    in_snap=$(awk -v p="$path" '$2 == p' "$work/snapshot" | wc -l)
    in_up=$(git -C "$work/up.git" ls-tree -r --name-only "$best" -- "$path" | wc -l)
    case "$in_snap$in_up" in
      10) echo "  added    $path" ;;
      01) echo "  MISSING  $path" ;;
      *) echo "  changed  $path" ;;
    esac
  done
  if [ -s "$work/scores" ]; then
    echo
    echo "closest candidates (differing files, commit):"
    sort -n -k1,1 -s "$work/scores" | head -n 5 | sed 's/^/  /'
  fi
  if [ -s "$work/ties" ]; then
    echo
    echo "tied candidates (differing files, commit, differing lines):"
    sed 's/^/  /' "$work/ties"
  fi
} | tee "$out/base.txt"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "sha=$best" >> "$GITHUB_OUTPUT"
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  { echo '```'; cat "$out/base.txt"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
fi
rm -rf "$work"
