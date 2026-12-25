#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: engrave.sh PIECE SHA PATCH OUT
#
# Engraves ftp/PIECE of MutopiaProject at SHA, with PATCH (a path under
# this directory, or empty) applied, by build-aux/engrave-piece.sh with
# point-and-click links, which do not change the layout, into OUT: the
# PDFs under pdf/a4 and pdf/letter, the MIDI files under midi, the log,
# and the metadata.
set -o errexit -o nounset -o pipefail -o xtrace
piece=$1 sha=$2 patch=$3 out=$4
here=$(cd "$(dirname "$0")" && pwd)
mkdir --parents "$out"
out=$(cd "$out" && pwd)
rm --recursive --force mp
git init --quiet mp
git -C mp remote add origin https://github.com/MutopiaProject/MutopiaProject.git
git -C mp fetch --quiet --depth 1 origin "$sha"
git -C mp checkout --quiet --detach FETCH_HEAD
if [[ -n $patch ]]; then
  git -C mp apply --verbose "$here/$patch"
fi
git -C mp status --short | tee "$out/patched-files.txt"
cd mp
sed 's/--define-default=no-point-and-click/--define-default=point-and-click/' \
  build-aux/engrave-piece.sh >build-aux/engrave-piece-pc.sh
chmod +x build-aux/engrave-piece-pc.sh
nix develop --command bash -c '
  set -o errexit -o nounset -o pipefail -o xtrace
  export LILYPOND_VERSION=$(lilypond --version | sed --quiet "1s/^GNU LilyPond \([0-9.]*\).*/\1/p")
  lilypond --version | head -1
  build-aux/engrave-piece-pc.sh "ftp/$0" "$1/pc" "$1/pc.meta" "$1/pc.log" "$1/pc-ly"
  if [[ ${PLAIN:-} == 1 ]]; then
    build-aux/engrave-piece.sh "ftp/$0" "$1/plain" "$1/plain.meta" "$1/plain.log" "$1/plain-ly"
  fi
' "$piece" "$out"
cat "$out/pc.meta"
grep --quiet '(status . ok)' "$out/pc.meta"
name=${piece##*/}
mkdir --parents "$out/pdf/a4" "$out/pdf/letter" "$out/midi"
for tag in a4 let; do
  dest=$out/pdf/${tag/let/letter}
  if [[ -f $out/pc/$name-$tag-pdfs.zip ]]; then
    unzip -q -o "$out/pc/$name-$tag-pdfs.zip" -d "$dest"
  else
    cp "$out/pc/$name-$tag.pdf" "$dest/$name.pdf"
  fi
done
if [[ -f $out/pc/$name-mids.zip ]]; then
  unzip -q -o "$out/pc/$name-mids.zip" -d "$out/midi"
elif [[ -f $out/pc/$name.mid ]]; then
  cp "$out/pc/$name.mid" "$out/midi/"
fi
find "$out/pdf" "$out/midi" -type f | sort >"$out/files.txt"
wc -l "$out/files.txt"
