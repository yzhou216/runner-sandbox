#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: repro.sh OUT UPDATES
#
# Run in the dev shell of a full clone of the project.  UPDATES has lines
# "COMMIT PIECE": for each, checks out the parent of COMMIT, runs
# convert-ly --edit --to=2.26.0 on every LilyPond file under ftp/PIECE
# (a file without \version from the lowest version of the piece, with
# --no-version), and writes the diff from that reproduction to COMMIT
# (the hand edits) to OUT/COMMIT.nofmt.diff.  Then runs nix fmt on the
# files that convert-ly changed and writes OUT/COMMIT.fmt.diff the same
# way, with a summary in OUT/repro.txt.
set -o errexit -o nounset -o pipefail
out=$1
updates=$2
mkdir -p -- "$out"
: >"$out/repro.txt"
# shellcheck source=/dev/null
source build-aux/piece-files.sh
while read -r commit piece; do
  [[ -n $commit ]] || continue
  git checkout --quiet --force --detach "$commit^"
  dir=ftp/$piece
  lowest=$(versions_of "$dir" | head -n 1)
  while IFS= read -r f; do
    v=$(version_of "$f")
    if [[ -z $v ]]; then
      convert-ly --edit --to=2.26.0 --from="$lowest" --no-version "$f" </dev/null || printf 'convert-ly failed: %s\n' "$f"
    else
      convert-ly --edit --to=2.26.0 "$f" </dev/null || printf 'convert-ly failed: %s\n' "$f"
    fi
    rm --force -- "$f~"
  done < <(sources_under "$dir") >"$out/$commit.convert.log" 2>&1
  git diff -R "$commit" -- "$dir" >"$out/$commit.nofmt.diff"
  mapfile -t changed < <(git diff --name-only -- "$dir" | grep --extended-regexp '\.(ly|ily|lyi)$' || true)
  nofmt=$(git diff -R --shortstat "$commit" -- "$dir")
  if ((${#changed[@]} > 0)); then nix fmt -- "${changed[@]}" >/dev/null 2>&1 || printf '%s nix fmt failed\n' "$commit" >>"$out/repro.txt"; fi
  git diff -R "$commit" -- "$dir" >"$out/$commit.fmt.diff"
  printf '%s %s lowest %s, %s files converted; to commit without fmt:%s; with fmt:%s\n' \
    "$commit" "$piece" "$lowest" "${#changed[@]}" "${nofmt:- none}" "$(git diff -R --shortstat "$commit" -- "$dir")" >>"$out/repro.txt"
  git checkout --quiet --force "$commit"
done <"$updates"
