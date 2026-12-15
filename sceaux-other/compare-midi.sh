#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare-midi.sh PUBLISHED BUILT
#
# Compares the notes of each MIDI file of the directory PUBLISHED with the
# file of the same name in the directory BUILT, with midi-notes.py, and
# lists the files that only one directory has.  Fails if a file differs or
# is missing.

set -o errexit -o nounset -o pipefail

published=$1 built=$2
here=$(dirname -- "$0")
status=0
same=0
while IFS= read -r name; do
  if [[ ! -e $built/$name ]]; then
    printf '%s: only published\n' "$name"
    status=1
  elif [[ ! -e $published/$name ]]; then
    printf '%s: only built\n' "$name"
    status=1
  elif out=$(python3 -I "$here/midi-notes.py" "$published/$name" "$built/$name"); then
    same=$((same + 1))
    printf '%s: %s\n' "$name" "$(head -n 1 <<<"$out")"
  else
    printf '%s: differs\n%s\n' "$name" "$out"
    status=1
  fi
done < <({ ls -- "$published"; ls -- "$built"; } | sort --unique --version-sort)
printf '%s files with the same notes\n' "$same"
exit "$status"
