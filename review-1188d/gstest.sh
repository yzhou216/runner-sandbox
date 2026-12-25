#!/usr/bin/env bash
# Ghostscript variants on the PostScript of the test, with what each keeps
set -o xtrace
ps=$1
d=$(dirname "$ps")
gs --version
head -c 3000 "$ps" | grep -a -n 'Font\|font' | head -20
grep -a -c 'findfont\|selectfont' "$ps"
for v in "r72000 -dNoOutputFonts -r72000" "r7200 -dNoOutputFonts -r7200" "r720 -dNoOutputFonts -r720" "fonts -r7200" "safer -dSAFER -dNoOutputFonts -r7200"; do
  set -- $v; tag=$1; shift
  gs -dBATCH -dNOPAUSE -sDEVICE=pdfwrite "$@" -o "$d/gs-$tag.pdf" "$ps" >"$d/gs-$tag.log" 2>&1
  echo "== $tag status $?"; tail -5 "$d/gs-$tag.log"
  python3 -I -c 'import pymupdf,sys; d=pymupdf.open(sys.argv[1]); p=d[0]; print("drawings", len(p.get_drawings()), "fonts", p.get_fonts(), "chars", len(p.get_text()), "contents", len(p.read_contents()))' "$d/gs-$tag.pdf"
done
