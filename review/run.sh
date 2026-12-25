#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: run.sh build PIECE TAG     (in nix develop of the MutopiaProject
#                                   checkout, from its root)
#        run.sh svg PIECE TAG
#
# build engraves the piece with build-aux/engrave-piece.sh into
# $WORK/TAG; svg engraves each of its scores again with the SVG backend and
# attrs.ily, in A4 and letter, into $WORK/TAG/svg.

set -o errexit -o nounset -o pipefail

mode=$1 piece=$2 tag=$3
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=${WORK:?}/$tag
res=${RESULTS:?}/$tag
mkdir --parents -- "$work" "$res"
LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
export LILYPOND_VERSION

case $mode in
build)
  start=$SECONDS
  build-aux/engrave-piece.sh "$piece" "$work/dist" "$work/meta.scm" "$work/build.log" "$work/ly"
  cp -- "$work/meta.scm" "$work/build.log" "$res/"
  ls -l "$work/dist" >"$res/dist.txt"
  mkdir --parents -- "$work/new/pdf/a4" "$work/new/pdf/let" "$work/new/mid"
  for f in "$work"/dist/*-a4-pdfs.zip; do unzip -q -o "$f" -d "$work/new/pdf/a4"; done
  for f in "$work"/dist/*-let-pdfs.zip; do unzip -q -o "$f" -d "$work/new/pdf/let"; done
  for f in "$work"/dist/*-mids.zip; do unzip -q -o "$f" -d "$work/new/mid"; done
  shopt -s nullglob
  for f in "$work"/dist/*-a4.pdf; do cp -- "$f" "$work/new/pdf/a4/$(basename -- "${f%-a4.pdf}").pdf"; done
  for f in "$work"/dist/*-let.pdf; do cp -- "$f" "$work/new/pdf/let/$(basename -- "${f%-let.pdf}").pdf"; done
  for f in "$work"/dist/*.mid; do cp -- "$f" "$work/new/mid/"; done
  cp -- "$work"/dist/*-preview.* "$res/" 2>/dev/null || true
  printf 'build seconds %d\n' $((SECONDS - start)) >>"$res/times.txt"
  ;;
svg)
  start=$SECONDS
  # shellcheck source=/dev/null
  source build-aux/piece-files.sh
  settings=$work/settings.ly
  if [[ ${PLAIN:-} == 1 ]]; then
    : >"$settings"
  else
    cp -- "$here/attrs.ily" "$settings"
  fi
  incl=()
  if ! sets_composer "$work/ly"; then
    printf '\\include "composers.ily"\n' >>"$settings"
    incl=(--include="$PWD/catalog")
  fi
  scores_of "$work/ly" >"$work/scores.tsv"
  cp -- "$work/scores.tsv" "$res/"
  mkdir --parents -- "$work/svg/a4" "$work/svg/let" "$work/svglog"
  jobs=$work/svgjobs.txt
  : >"$jobs"
  while IFS=$'\t' read -r root file output key; do
    for paper in a4 letter; do
      printf '%s\t%s\t%s\t%s\n' "$root" "$file" "$output" "$paper" >>"$jobs"
    done
  done <"$work/scores.tsv"
  export settings work
  export incl_opt=${incl[*]:-}
  svgrun() {
    local root file output paper tag
    IFS=$'\t' read -r root file output paper <<<"$1"
    tag=${paper/letter/let}
    # shellcheck disable=SC2086
    (cd -- "$root" && lilypond --loglevel=WARNING -dbackend=svg -dno-point-and-click \
      --define-default=paper-size="$paper" $incl_opt \
      --define-default=include-settings="$settings" \
      --output="$work/svg/$tag/$output" "$file" </dev/null) \
      >"$work/svglog/$output-$tag.log" 2>&1 || printf 'FAILED %s %s\n' "$output" "$paper" >>"$work/svglog/failed.txt"
  }
  export -f svgrun
  tr '\n' '\0' <"$jobs" | xargs --null --max-procs="$(nproc)" --max-args=1 bash -c 'svgrun "$1"' _
  for f in "$work"/svglog/*.log; do
    printf '== %s\n' "$(basename -- "$f")"
    cat -- "$f"
  done >"$res/svg.log"
  cp -- "$work/svglog/failed.txt" "$res/" 2>/dev/null || true
  printf 'svg seconds %d\n' $((SECONDS - start)) >>"$res/times.txt"
  ;;
esac
