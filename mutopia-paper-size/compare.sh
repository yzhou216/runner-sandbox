#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: compare.sh OLD NEW PIECES
#
# Compares the pieces listed in the file PIECES as the trees OLD and NEW
# engraved them, each a directory with build/meta, build/logs, and
# dist/ftp:
#
# - the status of each piece in both trees;
# - the size and rotation of every page of every PDF: A4 is 595.28 x
#   841.89 points and US letter 612 x 792, upright and without rotation;
# - the MIDI files of NEW, each of which must be byte for byte one of the
#   MIDI files of the same piece in OLD, whatever its name;
# - the number of warnings.
#
# Fails if NEW has a PDF of the wrong size or orientation, a MIDI file
# that OLD lacks, or a piece that engraved in OLD and fails in NEW.

set -o errexit -o nounset -o pipefail

old=$1
new=$2
pieces=$3
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
status=0

meta_status() { grep -o -E '\(status \. [a-z]+\)' "$1/build/meta/$2.scm" 2>/dev/null | sed -E 's/.* ([a-z]+)\)/\1/' || echo missing; }
meta_warnings() { grep -o -E '\(warnings \. [0-9]+\)' "$1/build/meta/$2.scm" 2>/dev/null | grep -o -E '[0-9]+' || echo -; }
meta_file() { grep -o -E "\\($3 \\. \"[^\"]*\"\\)" "$1/build/meta/$2.scm" 2>/dev/null | sed -E 's/.*"([^"]*)".*/\1/' || true; }

# Files of KEY of PIECE in TREE, unzipped into DIR
extract() {
  local tree=$1 piece=$2 key=$3 dir=$4 file
  mkdir -p -- "$dir"
  file=$(meta_file "$tree" "$piece" "$key")
  [[ -n $file && -f $tree/dist/ftp/$piece/$file ]] || return 0
  if [[ $file == *.zip ]]; then
    unzip -q -o "$tree/dist/ftp/$piece/$file" -d "$dir"
  else
    cp -- "$tree/dist/ftp/$piece/$file" "$dir/"
  fi
}

# Problems of the pages of the PDFs under DIR for the paper KEY
check_pages() {
  local dir=$1 key=$2 width height pdf
  if [[ $key == a4 ]]; then width=595.28 height=841.89; else width=612 height=792; fi
  find "$dir" -name '*.pdf' -print0 | sort -z | while IFS= read -r -d '' pdf; do
    pdfinfo -f 1 -l 100000 "$pdf" 2>/dev/null |
      awk -v w="$width" -v h="$height" -v name="${pdf#"$dir"/}" '
        /^Page +[0-9]+ size:/ { n++; size[$2] = $4 " x " $6; ok[$2] = ($4 - w < 1 && w - $4 < 1 && $6 - h < 1 && h - $6 < 1) }
        /^Page +[0-9]+ rot:/ { rot[$2] = $4 }
        END {
          for (p in size) if (!ok[p] || rot[p] != 0) { bad++; example = "page " p ": " size[p] ", rotated " rot[p] }
          if (bad) printf "%s: %d of %d pages wrong, such as %s\n", name, bad, n, example
        }'
    # Music turned sideways on an upright page: most text matrices of the
    # uncompressed content, which place the glyphs of the music too, turn
    # by a quarter
    uncompressed "$pdf" "$work/plain.pdf"
    grep -a -o -E '(-?[0-9.]+ ){6}Tm' "$work/plain.pdf" |
      awk -v name="${pdf#"$dir"/}" '
        { n++; if ($1 == 0 && $2 != 0) turned++ }
        END { if (turned * 2 > n) printf "%s: music turned sideways (%d of %d text matrices)\n", name, turned, n }'
  done
}

# Copy of the PDF IN with uncompressed streams in OUT
uncompressed() {
  if command -v qpdf >/dev/null; then
    qpdf --qdf --object-streams=disable "$1" "$2" 2>/dev/null || true
  else
    mutool clean -d "$1" "$2" 2>/dev/null || true
  fi
}

counts() { printf '%s' "$(wc -l <"$1")"; }
: >"$work/status-changes" >"$work/pdf-old" >"$work/pdf-new" >"$work/midi" >"$work/warnings"
same_midi=0 total_pdfs=0

while IFS= read -r piece; do
  [[ -n $piece ]] || continue
  so=$(meta_status "$old" "$piece")
  sn=$(meta_status "$new" "$piece")
  [[ $so == "$sn" ]] || printf '%s: %s -> %s\n' "$piece" "$so" "$sn" >>"$work/status-changes"
  if [[ $so == ok && $sn != ok ]]; then status=1; fi
  for tree in old new; do
    root=$([[ $tree == old ]] && echo "$old" || echo "$new")
    for key in a4 letter; do
      extract "$root" "$piece" "$key" "$work/$tree/$piece/$key"
      [[ $tree == old ]] || total_pdfs=$((total_pdfs + $(find "$work/$tree/$piece/$key" -name '*.pdf' | wc -l)))
      check_pages "$work/$tree/$piece/$key" "$key" | sed "s|^|$piece/$key/|" >>"$work/pdf-$tree"
    done
    extract "$root" "$piece" midi "$work/$tree/$piece/midi"
  done
  find "$work/old/$piece/midi" -type f -exec sha256sum {} + | cut -d' ' -f1 | sort -u >"$work/old-hashes"
  while IFS= read -r -d '' mid; do
    if grep -q -x "$(sha256sum "$mid" | cut -d' ' -f1)" "$work/old-hashes"; then
      same_midi=$((same_midi + 1))
    else
      printf '%s: %s matches no MIDI file of the old tree\n' "$piece" "${mid##*/}" >>"$work/midi"
      status=1
    fi
  done < <(find "$work/new/$piece/midi" -type f -print0)
  wo=$(meta_warnings "$old" "$piece")
  wn=$(meta_warnings "$new" "$piece")
  if [[ $wo != "$wn" ]]; then
    printf '%s: %s -> %s\n' "$piece" "$wo" "$wn" >>"$work/warnings"
    if [[ -f $new/build/logs/$piece.log ]]; then
      grep 'warning:' "$new/build/logs/$piece.log" | sed -E 's#^.*warning: #    #' | sort | uniq -c | sort -rn | head -n 3 >>"$work/warnings"
    fi
  fi
done <"$pieces"

[[ ! -s $work/pdf-new ]] || status=1

printf 'Pieces: %s\n' "$(grep -c . "$pieces")"
printf 'Status: %s ok in old, %s ok in new\n' \
  "$(grep -r -l -F "(status . ok)" "$old/build/meta" 2>/dev/null | wc -l)" \
  "$(grep -r -l -F "(status . ok)" "$new/build/meta" 2>/dev/null | wc -l)"
printf 'Changes of status (%s):\n' "$(counts "$work/status-changes")"
sed 's/^/  /' "$work/status-changes"
printf 'PDFs of new: %s, of which with a wrong page size or rotation (%s):\n' "$total_pdfs" "$(counts "$work/pdf-new")"
sed 's/^/  /' "$work/pdf-new"
printf 'PDFs of old with a wrong page size or rotation: %s\n' "$(counts "$work/pdf-old")"
sed 's/^/  /' "$work/pdf-old"
printf 'MIDI files of new that equal one of old: %s; others (%s):\n' "$same_midi" "$(counts "$work/midi")"
sed 's/^/  /' "$work/midi"
printf 'Pieces whose number of warnings changed (%s):\n' "$(grep -c -v '^    ' "$work/warnings" || true)"
sed 's/^/  /' "$work/warnings"
exit "$status"
