#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: variants.sh OUT PIECE...
#
# Run in the MutopiaProject checkout, in the shell of nix develop, with the
# lilypond of wrap.sh first on the PATH.  For each PIECE, checks out each
# of its states in states.tsv (piece, label, commit), turns on
# point-and-click (pnc.sh), engraves the piece with make, and copies the
# log, the meta file, the published files, and a list of the warnings to
# OUT/PIECE/LABEL.  STATUS there holds the exit status of make.
set -o errexit -o nounset -o pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
out=$1
shift
for piece in "$@"; do
  mapfile -t rows < <(awk -F '\t' -v p="$piece" '$1 == p { print $2 "\t" $3 }' "$here/states.tsv")
  for row in "${rows[@]}"; do
    label=${row%%$'\t'*}
    sha=${row#*$'\t'}
    dir=$out/$piece/$label
    mkdir -p -- "$dir"
    git checkout --quiet --force --detach "$sha"
    git clean --quiet --force -d -x -- build dist
    bash "$here/pnc.sh" >/dev/null
    find "ftp/$piece" -xtype l -delete
    git log -1 --format='%H %s' >"$dir/commit.txt"
    status=0
    make --keep-going --jobs="$(nproc)" PIECES_UNDER="$piece" pieces >"$dir/make.log" 2>&1 || status=$?
    printf '%s\n' "$status" >"$dir/STATUS"
    printf '%s %s %s\n' "$piece" "$label" "$status"
    [[ -f build/logs/$piece.log ]] && cp -- "build/logs/$piece.log" "$dir/piece.log"
    [[ -f build/meta/$piece.scm ]] && cp -- "build/meta/$piece.scm" "$dir/meta.scm"
    if [[ -d dist/ftp/$piece ]]; then
      mkdir -p -- "$dir/dist"
      cp --recursive -- "dist/ftp/$piece/." "$dir/dist/"
    fi
    if [[ -f $dir/piece.log ]]; then
      awk '/^### run / { run = $3 " " $4; next } /warning|error|Assertion|compress|ERROR|failed/ { print run ": " $0 }' \
        "$dir/piece.log" | sed -E 's|file=[^ ]*/|file=|; s|[^ :]*/([^/ :]+\.i?ly)|\1|g' | sort | uniq --count >"$dir/warnings.txt"
    fi
  done
done
