#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: published.sh (in the directory of the downloaded ev-h* artifacts)
#
# Downloads the MIDI files published on www.mutopiaproject.org for the two
# pieces and compares the notes of each with the file of the same name of
# the head jobs, with midi-notes.py.
set -o errexit -o nounset -o pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
for d in ev-h*; do mkdir -p "x/$d"; tar --extract --gzip --file="$d/evidence.tgz" --directory="x/$d"; done
for piece in CharpentierMA/H490/DavidEtJonathas RameauJP/HippolyteEtAricie; do
  printf '#### %s\n' "$piece"
  mkdir -p "pub/$piece"
  url=https://www.mutopiaproject.org/ftp/$piece/
  curl --fail --silent --show-error --location "$url" >"pub/$piece/index.html"
  grep -o -E 'href="[^"]+\.(zip|mid|pdf|png|ly)"' "pub/$piece/index.html" | sed 's/^href="//; s/"$//' | sort -u | tee "pub/$piece/list.txt"
  while IFS= read -r f; do
    case $f in
      *mids.zip|*.mid)
        curl --fail --silent --show-error --location --output "pub/$piece/$(basename -- "$f")" "$url${f##*/}"
        ;;
    esac
  done <"pub/$piece/list.txt"
  mkdir -p "pub/$piece/mid"
  for z in "pub/$piece"/*.zip; do [[ -e $z ]] && python3 -I -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1]); [print(i.filename) for i in z.infolist()]; z.extractall(sys.argv[2])' "$z" "pub/$piece/mid"; done
  for m in "pub/$piece"/*.mid; do [[ -e $m ]] && cp -- "$m" "pub/$piece/mid/"; done
  same=0 total=0 missing=0
  while IFS= read -r -d '' m; do
    b=$(basename -- "$m")
    total=$((total + 1))
    new=$(find x -path "*/evidence/midi/$piece/*" -name "$b.notes" | head -n 1)
    if [[ -z $new ]]; then printf 'only published: %s\n' "$b"; missing=$((missing + 1)); continue; fi
    python3 -I "$here/midi-notes.py" "$m" >"$m.notes"
    if cmp --quiet "$m.notes" "$new"; then same=$((same + 1)); else
      printf -- '-- differs: %s (%s)\n' "$b" "$new"
      diff "$m.notes" "$new" | head -n 40 || true
      printf '   lines: published %s new %s\n' "$(wc -l <"$m.notes")" "$(wc -l <"$new")"
    fi
  done < <(find "pub/$piece/mid" -name '*.mid' -print0 | sort -z)
  find x -path "*/evidence/midi/$piece/*" -name '*.notes' | sed 's|.*/||; s|\.notes$||' | sort -u >new.txt
  find "pub/$piece/mid" -name '*.mid' | sed 's|.*/||' | sort -u >old.txt
  printf 'only new: %s\n' "$(comm -13 old.txt new.txt | tr '\n' ' ')"
  printf 'SUMMARY %s: %s published, %s same notes, %s missing in new\n' "$piece" "$total" "$same" "$missing"
done
