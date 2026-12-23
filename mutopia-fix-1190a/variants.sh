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
# Converts the LilyPond files of PIECE as build-aux/engrave-piece.sh does,
# then makes the hand edits of the update of PIECE on the branch, so that
# a state in the old syntax engraves as it will after its update
convert_first() {
  local piece=$1 dir=ftp/$1 declared lowest file version from
  # shellcheck disable=SC1091
  source build-aux/piece-files.sh
  declared=$(versions_of "$dir")
  lowest=${declared%%$'\n'*}
  while IFS= read -r file; do
    version=$(version_of "$file")
    from=()
    if [[ -z $version ]]; then
      version=$lowest
      from=(--from="$version" --no-version)
    fi
    if [[ $(series_of "$version") != 2.26 ]]; then
      convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null
      rm --force -- "$file~"
    fi
  done < <(sources_under "$dir")
  case $piece in
    ChopinFF/O10/chp-10-01 | ChopinFF/O28/Chop-28-4a)
      grep --recursive --files-with-matches --extended-regexp '\\deprecated(cresc|dim)' "$dir" |
        xargs --no-run-if-empty sed --in-place --regexp-extended 's/\\deprecatedcresc\b/\\cresc/g; s/\\deprecateddim\b/\\dim/g'
      ;;
    BeethovenLv/O55/BeethovenSymphony3)
      git show "fix1190:$dir/BeethovenSymphony3-lys/defs.ily" >"$dir/BeethovenSymphony3-lys/defs.ily"
      ;;
    MozartWA/KV478/k478 | HughesJ/CwmRhondda)
      # Tagline in LaTeX joined with + becomes markup, as in TownerDB/TrustAndObey
      file=$(grep --recursive --files-with-matches --line-regexp --fixed-strings --file="$here/tagline-old.txt" "$dir")
      awk 'FILENAME == ARGV[1] { old = $0; next }
        FILENAME == ARGV[2] { new = new sep $0; sep = "\n"; next }
        $0 == old { print new; n++; next }
        { print }
        END { exit n != 1 }' "$here/tagline-old.txt" "$here/tagline-new.txt" "$file" >"$file.new"
      mv -- "$file.new" "$file"
      ;;
  esac
}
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
    if grep --quiet --line-regexp --fixed-strings -- "$piece" "$here/convert-first.txt"; then
      convert_first "$piece"
    fi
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
