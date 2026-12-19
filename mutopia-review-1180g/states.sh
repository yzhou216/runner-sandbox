#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: states.sh PIECE OUT STATE...
#
# Engraves the piece directory PIECE of the project checkout in the current
# directory once for each STATE, in order, and writes what each wrote to
# OUT/N-STATE: dist (the files of the piece in dist/ftp, with each zip
# unpacked into a directory of the same name), log (the build log of the
# piece), meta, and warnings.txt.  A STATE is a commit, whose piece
# directory replaces that of the checkout, or rev-COMMIT, the piece
# directory of HEAD_SHA with the change of COMMIT to it reverted by patch,
# or p-NAME, the piece directory of HEAD_SHA with patches/NAME.diff of the
# session directory SESSION applied.
# It then compares each state with the one before it file by file and
# writes OUT/changes.txt.  The lilypond of the PATH must be the wrapper
# that prints its arguments, as in the workflow.
set -o errexit -o nounset -o pipefail

piece=$1 out=$2
shift 2
[[ -n $piece && -n $out ]] || exit 2
mkdir -p -- "$out"
n=0
prev=
: >"$out/changes.txt"
for state in "$@"; do
  n=$((n + 1))
  dir=$out/$n-$state
  mkdir -p -- "$dir"
  rm -rf -- "ftp/$piece"
  if [[ $state == rev-* ]]; then
    git checkout "${HEAD_SHA:?}" -- "ftp/$piece"
    git show --format= "${state#rev-}" -- "ftp/$piece" |
      patch --reverse --strip=1 --fuzz=3 --no-backup-if-mismatch | tee "$dir/patch.txt"
  elif [[ $state == p-* ]]; then
    git checkout "${HEAD_SHA:?}" -- "ftp/$piece"
    patch --strip=1 --no-backup-if-mismatch <"${SESSION:?}/patches/${state#p-}.diff" | tee "$dir/patch.txt"
  else
    git checkout "$state" -- "ftp/$piece"
  fi
  find "ftp/$piece" -xtype l -print -delete
  rm -rf -- build dist
  make --keep-going PIECES_UNDER="$piece" pieces >"$dir/make.log" 2>&1 || true
  name=${piece##*/}
  cp -- "build/logs/$piece.log" "$dir/log" 2>/dev/null || : >"$dir/log"
  cp -- "build/meta/$piece.scm" "$dir/meta" 2>/dev/null || : >"$dir/meta"
  mkdir -p -- "$dir/dist"
  if [[ -d dist/ftp/$piece ]]; then
    cp -r -- "dist/ftp/$piece/." "$dir/dist/"
    for zip in "$dir/dist/"*.zip; do
      [[ -f $zip ]] || continue
      mkdir -p -- "$zip.d"
      unzip -q -o -- "$zip" -d "$zip.d"
    done
  fi
  awk -v state="$state" '
    /^== lilypond / { paper = ""; o = ""; inrun = 1 }
    inrun && match($0, /paper-size=[a-z0-9]+/) { paper = substr($0, RSTART + 11, RLENGTH - 11) }
    inrun && match($0, /--output=[^ ]*/) { o = substr($0, RSTART + 9, RLENGTH - 9); sub(/.*\//, "", o); inrun = 0; next }
    inrun { next }
    /warning|error|Assertion|Not smart|programming/ { print state ": " paper " " o ": " $0 }
  ' "$dir/log" | sed --regexp-extended 's|: /[^:]*/([^/:]+:[0-9]+:)|: \1|' >"$dir/warnings.txt"
  printf '== %s %s: status %s, %s warning lines\n' "$n" "$state" \
    "$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$dir/meta")" "$(wc -l <"$dir/warnings.txt")" |
    tee -a "$out/changes.txt"
  if [[ -n $prev ]]; then
    (cd "$dir/dist" && find . -type f ! -name '*.zip' | LC_ALL=C sort) >"$dir/files.txt"
    (cd "$prev/dist" && find . -type f ! -name '*.zip' | LC_ALL=C sort) >"$prev/files.txt"
    LC_ALL=C sort -u "$prev/files.txt" "$dir/files.txt" | while IFS= read -r f; do
      if [[ ! -f $prev/dist/$f ]]; then
        r='new'
      elif [[ ! -f $dir/dist/$f ]]; then
        r='gone'
      elif cmp --quiet -- "$prev/dist/$f" "$dir/dist/$f"; then
        r='same'
      else
        r='differs'
      fi
      printf '   %s %s\n' "$r" "$f"
    done | tee -a "$out/changes.txt"
  fi
  prev=$dir
done
