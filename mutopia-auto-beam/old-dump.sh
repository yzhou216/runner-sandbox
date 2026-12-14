#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: old-dump.sh LPROOT MUTOPIA OUT PIECE...
#
# Engraves each piece of the checkout MUTOPIA with the old LilyPond that
# made its published PDF, from the binaries installed under LPROOT/VERSION,
# and writes the beams of each entry to OUT/beams/PIECE/ENTRY.beams and the
# messages of LilyPond to OUT/logs/PIECE/ENTRY.log.  The published PDF
# names the LilyPond that made it: 2.4 to 2.8 are engraved with 2.8.8,
# 2.9 and 2.10 with 2.10.33, and later ones with 2.12.3.  Files of an older
# series are converted with the convert-ly of that binary; a file that
# declares 2.13 is given 2.12.3.  OUT/status.tsv gets piece, published
# version, binary, and status.

set -o nounset -o pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
. "$here/common.sh"
lproot=$1 mutopia=$2 out=$3
shift 3
mkdir -p "$out/beams" "$out/logs" "$out/pdf"
work=$(mktemp -d)
export here lproot mutopia out work

published_version() {
  local piece=$1 name=${1##*/} dir=$out/pdf/$1
  mkdir -p "$dir"
  if curl --silent --fail --location --retry 3 -o "$dir/a4.pdf" \
    "https://www.mutopiaproject.org/ftp/$piece/$name-a4.pdf"; then
    :
  elif curl --silent --fail --location --retry 3 -o "$dir/a4.zip" \
    "https://www.mutopiaproject.org/ftp/$piece/$name-a4-pdfs.zip"; then
    unzip -q -o -d "$dir/zip" "$dir/a4.zip"
    cp "$(find "$dir/zip" -name '*.pdf' | sort | head -n 1)" "$dir/a4.pdf"
  else
    printf 'none\n'
    return
  fi
  grep -a -o -m 1 -E 'Creator ?\(LilyPond [0-9.]+' "$dir/a4.pdf" | grep -o -E '[0-9.]+$' | head -n 1 || printf 'unknown\n'
}

binary_for() {
  case $(series_of "$1") in
    2.4 | 2.5 | 2.6 | 2.7 | 2.8) printf '2.8.8\n' ;;
    2.9 | 2.10) printf '2.10.33\n' ;;
    *) printf '2.12.3\n' ;;
  esac
}

# Include of FILE after the \version statement of ENTRY, or at its top
inject() {
  local entry=$1 file=$2
  if grep -q -E "$version_re" "$entry"; then
    INC="\\include \"$file\"" awk '
      { print }
      !done && /^(\xef\xbb\xbf)?[ \t]*\\version[ \t]*"/ { print ENVIRON["INC"]; done = 1 }
    ' "$entry" >"$entry.new" && mv "$entry.new" "$entry"
  else
    { printf '\\include "%s"\n' "$file"; cat "$entry"; } >"$entry.new" && mv "$entry.new" "$entry"
  fi
}

one() {
  . "$here/common.sh"
  eval "$(declare -f published_version binary_for inject)"
  local piece=$1
    local name=${piece##*/} pub bin lp dir lowest status file v from entry rel base
    pub=$(published_version "$piece")
    [[ $pub =~ ^[0-9] ]] || pub=$(lowest_of "$mutopia/ftp/$piece")
    bin=$(binary_for "$pub")
    lp=$lproot/$bin/bin
    cp -r "$mutopia/ftp/$piece" "$work/$name"
    dir=$work/$name
    lowest=$(lowest_of "$dir")
    status=ok
    # Conversion to the series of the binary, or 2.12.3 for 2.13
    while IFS= read -r file; do
      v=$(version_of "$file")
      from=()
      if [[ -z $v ]]; then v=$lowest; from=(--from="$lowest" --no-version); fi
      if [[ $(series_of "$v") == 2.13 ]]; then
        sed -i -E "s/${version_re}/\\1\\\\version \"2.12.3\"/" "$file"
      elif [[ $(printf '%s\n%s\n' "$v" "$bin" | sort -V | head -n 1) == "$v" &&
        $(series_of "$v") != $(series_of "$bin") ]]; then
        if ! "$lp/convert-ly" --edit "${from[@]}" "$file" >/dev/null 2>"$work/$name.convert.log"; then
          # Rule 2.5.21 only refuses auto-beam settings; go on after it
          "$lp/convert-ly" --edit --from=2.5.21 ${from[1]:+--no-version} "$file" >/dev/null 2>>"$work/$name.convert.log" || status=convert-failed
        fi
        mkdir -p "$out/logs/$piece"
        cat "$work/$name.convert.log" >>"$out/logs/$piece/convert.log"
      fi
    done < <(sources_under "$dir")
    mapfile -t entries < <(entries_of "$dir")
    for entry in "${entries[@]}"; do
      rel=${entry#"$dir"/}
      mkdir -p "$out/beams/$piece/$(dirname "$rel")" "$out/logs/$piece/$(dirname "$rel")" "$work/out/$name"
      inject "$entry" "$here/beamdump-old.ly"
      base=${entry##*/}
      if ! (cd "${entry%/*}" && timeout 1800 "$lp/lilypond" -dno-point-and-click \
        --output="$work/out/$name/${base%.ly}" "$base" </dev/null) >"$out/logs/$piece/$rel.log" 2>&1; then
        status=failed
      fi
      grep '^BEAMDUMP' "$out/logs/$piece/$rel.log" | sed 's/^BEAMDUMP *//' >"$out/beams/$piece/$rel.beams"
      sed -i '/^BEAMDUMP/d' "$out/logs/$piece/$rel.log"
    done
    printf '%s\t%s\t%s\t%s\t%s\n' "$piece" "$pub" "$bin" "$status" "$(find "$out/beams/$piece" -name '*.beams' -exec cat {} + | wc -l)" 
}
export -f one published_version binary_for inject

printf '%s\n' "$@" | xargs -d '\n' -P "$(nproc)" -I '{}' bash -c 'one "$1"' _ '{}' | sort | tee "$out/status.tsv"
