#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce.sh OUT COMMIT:PIECE...
#
# Run in a clone of the project with convert-ly 2.26.0 and ly on the PATH.
# For each update commit, checks out its parent and converts the files of
# its piece as upgrade_piece of flake/piece.sh does (convert-ly, then ly
# reformat, then the blank lines at the end removed), without any hand
# edit, and writes to OUT/SHA.diff the difference from the commit, which
# should hold only the hand edits that its message lists, to OUT/SHA.log
# the messages of convert-ly, and to OUT/SHA.stat the stat of the diff.
set -o errexit -o nounset -o pipefail
out=$1
shift
mkdir -p -- "$out"
fn=$(mktemp)
for arg in "$@"; do
  c=${arg%%:*}
  dir=ftp/${arg#*:}
  git checkout --quiet --force "$c^"
  # upgrade_piece of the commit's own piece.sh
  sed --quiet '/^upgrade_piece() {$/,/^}$/p' flake/piece.sh >"$fn"
  # shellcheck source=/dev/null
  source build-aux/piece-files.sh
  # shellcheck source=/dev/null
  source "$fn"
  report() { printf 'REPORT %s %s\n' "$1" "$2"; }
  series=$(series_of "$(lilypond --version | sed --quiet '1s/.* \([0-9][0-9.]*\).*/\1/p')")
  {
    printf 'commit %s piece dir %s series %s\n' "$c" "$dir" "$series"
    upgrade_piece "$dir" || printf 'upgrade_piece status %s\n' "$?"
  } >"$out/$c.log" 2>&1
  git diff "$c" -- "$dir" >"$out/$c.diff" || true
  git diff --stat "$c" -- "$dir" >"$out/$c.stat" || true
  git checkout --quiet --force "$c"
done
