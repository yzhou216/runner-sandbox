#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave.sh NAME
#
# Engraves the job NAME of jobs.json in the clone of the project in the
# current directory: checks out its commit, which fix.bundle holds on top
# of BASE of the project, deletes the files of its drop
# list (paths under ftp/), applies its patches (files of patches/, with git
# apply), and runs make pieces for its pieces with the build of that tree
# and LilyPond 2.26.0 of its flake, in the locale of the job (C, as CI, by
# default), on both papers.  wrap.sh labels each run and, unless the job
# sets color to false, runs it again in color for scan.py (unless it sets
# scan to false), staffgaps.py, and inkpast.py.
# Writes evidence/ (small), raw.tgz (scan rows), and pdfs.tar.
set -o errexit -o nounset -o pipefail
name=$1
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
job=$(jq --exit-status --arg n "$name" '.[] | select(.name == $n)' "$here/jobs.json")
commit=$(jq --raw-output .commit <<<"$job")
mapfile -t patches < <(jq --raw-output '.patches // [] | .[]' <<<"$job")
mapfile -t pieces < <(jq --raw-output '.pieces[]' <<<"$job")
color=$(jq --raw-output 'if .color == false then "false" else "true" end' <<<"$job")
scan=$(jq --raw-output 'if .scan == false then "false" else "true" end' <<<"$job")
mapfile -t drop < <(jq --raw-output '.drop // [] | .[]' <<<"$job")
loc=$(jq --raw-output '.locale // "C"' <<<"$job")
mkdir -p evidence
git config user.name sandbox
git config user.email sandbox@example.org
git fetch --quiet --depth=1 origin "$BASE"
git fetch --quiet "$here/fix.bundle" '+refs/heads/*:refs/remotes/bundle/*'
git checkout --quiet --detach "$commit"
{
  git log -1 --format='checkout %H %s'
  if ((${#drop[@]} > 0)); then
    for d in "${drop[@]}"; do git rm --quiet -- "ftp/$d"; printf 'dropped %s\n' "$d"; done
    git commit --quiet --message="drop entry files"
  fi
  for p in "${patches[@]}"; do
    git apply --index "$here/patches/$p"
    git commit --quiet --message="variant patch $p"
    printf 'applied %s\n' "$p"
  done
} | tee evidence/tree.txt
for p in "${pieces[@]}"; do find "ftp/$p" -xtype l -print -delete; done
printf '%s\n' "${pieces[@]}" >evidence/pieces.txt
jq --raw-output '.textpages // [] | .[]' <<<"$job" >evidence/textpages.txt
export COLLIDE_SCM=$here/color.scm
if [[ $color == true ]]; then export COLLIDE_DIR=$PWD/colored; fi
# shellcheck disable=SC2016
LC_ALL=$loc LANG=$loc LOC=$loc PIECES="${pieces[*]}" HERE=$here nix develop --command bash -c '
  export LC_ALL=$LOC LANG=$LOC
  locale | head -n 2
  lilypond --version | head -n 1
  bash "$HERE/wrap.sh" "$RUNNER_TEMP/wrap"
  export PATH=$RUNNER_TEMP/wrap:$PATH
  start=$SECONDS
  make --keep-going --jobs="$(nproc)" PIECES_UNDER="$PIECES" pieces || true
  printf "make pieces took %s s\n" "$((SECONDS - start))"
  for target in check-pieces check-glyphs; do
    status=0
    make PIECES_UNDER="$PIECES" "$target" || status=$?
    printf "%s %s\n" "$target" "$status"
  done' 2>&1 | tee evidence/make.log
for piece in "${pieces[@]}"; do
  printf '== %s\n' "$piece"
  if [[ -f build/meta/$piece.scm ]]; then
    grep -E '^ \((status|warnings|files|lilypond) ' "build/meta/$piece.scm" || true
  else
    printf 'missing meta\n'
  fi
  if [[ -f build/logs/$piece.log ]]; then
    awk '/^### run / { run = $3 " " $4; next } NF { print run ": " $0 }' "build/logs/$piece.log" |
      sed -E 's|file=[^ ]*/|file=|; s|[^ :]*/tmp[.][^/ ]*/ly/[^/ ]*/||g' | sort | uniq -c
  fi
done >evidence/warnings.txt
mkdir -p allpdf mids
for piece in "${pieces[@]}"; do
  for z in "dist/ftp/$piece"/*-pdfs.zip; do
    [[ -e $z ]] || continue
    paper=$(basename "$z" -pdfs.zip); paper=${paper##*-}
    mkdir -p "allpdf/$piece/$paper"
    python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$z" "allpdf/$piece/$paper"
  done
  for f in "dist/ftp/$piece"/*.pdf; do
    [[ -e $f ]] || continue
    paper=$(basename "$f" .pdf); paper=${paper##*-}
    mkdir -p "allpdf/$piece/$paper"
    cp -- "$f" "allpdf/$piece/$paper/"
  done
  for z in "dist/ftp/$piece"/*-mids.zip; do
    [[ -e $z ]] || continue
    python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$z" "mids/$piece"
  done
  for f in "dist/ftp/$piece"/*.mid; do
    [[ -e $f ]] || continue
    mkdir -p "mids/$piece"; cp -- "$f" "mids/$piece/"
  done
done
while IFS= read -r -d '' m; do
  rel=${m#mids/}
  mkdir -p "evidence/midi/$(dirname -- "$rel")"
  python3 -I "$here/midi-notes.py" "$m" >"evidence/midi/$rel.notes" || true
done < <(find mids -name '*.mid' -print0)
# Published files of each piece, the entries of their archives, the size
# of each preview, and checksums of the PDFs and MIDI files
for piece in "${pieces[@]}"; do
  printf '== %s\n' "$piece"
  ls -l "dist/ftp/$piece" 2>&1 || true
  for z in "dist/ftp/$piece"/*.zip; do
    [[ -e $z ]] || continue
    printf -- '-- %s\n' "$z"
    python3 -I -c 'import sys, zipfile; [print(i.filename, i.file_size) for i in zipfile.ZipFile(sys.argv[1]).infolist()]' "$z"
  done
  for p in "dist/ftp/$piece"/*-preview.png; do
    [[ -e $p ]] || continue
    python3 -I -c 'import struct, sys; d = open(sys.argv[1], "rb").read(24); print(sys.argv[1], *struct.unpack(">II", d[16:24]))' "$p"
  done
done >evidence/dist.txt
# Notes of each MIDI file against the published file of the same number,
# from the archive of the job's published URL, with the published prefix
# renamed as the job says
jq --compact-output '.published // [] | .[]' <<<"$job" | while IFS= read -r pub; do
  piece=$(jq --raw-output .piece <<<"$pub")
  url=$(jq --raw-output .url <<<"$pub")
  from=$(jq --raw-output '.from // ""' <<<"$pub")
  to=$(jq --raw-output '.to // ""' <<<"$pub")
  mkdir -p "pub/$piece"
  curl --fail --silent --show-error --location --output "pub/$piece/mids.zip" "$url"
  python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "pub/$piece/mids.zip" "pub/$piece"
  printf '== %s %s\n' "$piece" "$url"
  printf 'published: %s, engraved: %s\n' "$(find "pub/$piece" -name '*.mid' | wc -l)" "$(find "mids/$piece" -name '*.mid' | wc -l)"
  find "pub/$piece" -name '*.mid' | sort | while IFS= read -r old; do
    base=$(basename -- "$old")
    if [[ -n $from ]]; then base=$to${base#"$from"}; fi
    new=$(find "mids/$piece" -name "$base" | head -n 1)
    if [[ -z $new ]]; then printf '%s: no engraved file %s\n' "$(basename -- "$old")" "$base"; continue; fi
    printf '%s %s: %s\n' "$(basename -- "$old")" "$base" "$(python3 -I "$here/midi-notes.py" "$old" "$new" | tr '\n' ' ')"
  done
  jq --raw-output '.tracks // [] | .[]' <<<"$job" | while IFS= read -r t; do
    printf -- '-- tracks of %s, published then engraved\n' "$t"
    python3 -I "$here/tracks.py" "$(find "pub/$piece" -name "$t" | head -n 1)"
    python3 -I "$here/tracks.py" "$(find "mids/$piece" -name "$t" | head -n 1)"
  done
done >evidence/published.txt 2>&1 || true
find allpdf mids "dist/ftp" -type f \( -name '*.pdf' -o -name '*.mid' -o -name '*.png' \) -exec md5sum {} + | sort -k 2 >evidence/md5.txt || true
find allpdf -name '*.pdf' | sort >evidence/pdfs.txt
PY='(builtins.getFlake "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf p.shapely p.numpy p.fonttools])'
HERE=$here SCAN=$scan nix shell --impure --expr "$PY" --command bash -c '
  set -o errexit -o nounset -o pipefail
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$HERE/gaps.py" >evidence/gaps.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$HERE/textoverprint.py" >evidence/textoverprint.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$HERE/overrun.py" >evidence/overrun.txt
  # Text lines of the pages the job names as PAPER:PAGE
  while IFS=: read -r paper page; do
    for pdf in allpdf/*/*/*/"$paper"/*.pdf; do
      [[ -e $pdf ]] && python3 -I "$HERE/pagetext.py" "$pdf" "$page"
    done
  done <evidence/textpages.txt >evidence/pagetext.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$HERE/pagehash.py" >evidence/pages.txt
  mkdir -p scan
  if [[ -d colored ]]; then
    if [[ $SCAN == true ]]; then
      start=$SECONDS
      i=0
      find colored -mindepth 3 -maxdepth 3 -type d | sort | while IFS= read -r d; do
        i=$((i + 1)); printf "%s\0%s\0" "scan/$i.tsv" "$d"
      done | xargs --null --no-run-if-empty --max-args=2 --max-procs="$(nproc)" python3 -I "$HERE/scan.py"
      printf "scan took %s s\n" "$((SECONDS - start))"
      python3 -I "$HERE/classify.py" evidence/classified scan/*.tsv
    fi
    python3 -I "$HERE/staffgaps.py" colored >evidence/staffgaps.txt
    find colored -mindepth 3 -maxdepth 3 -type d -print0 | sort --zero-terminated |
      xargs --null --no-run-if-empty python3 -I "$HERE/inkpast.py" >evidence/inkpast.txt
    mkdir -p evidence/sys
    for f in colored/*/*/*/grobs.tsv.sys; do
      [[ -e $f ]] || continue
      cp -- "$f" "evidence/sys/$(basename -- "$(dirname -- "$(dirname -- "$f")")").$(basename -- "$(dirname -- "$f")").sys"
    done
    for d in colored/*/*/*; do
      [[ -f $d/log.txt ]] || continue
      printf "== %s\n" "$d"; grep -E "warning|error|failed|collide:" "$d/log.txt" | sort | uniq -c || true
      grep -E "^  tail: " "$d/log.txt" || true
      [[ -s $d/grobs.tsv ]] || printf "empty grobs.tsv\n"
    done >evidence/colored-logs.txt
    # Marks and text grobs of each colored run, to find marks printed twice
    for d in colored/*/*/*; do
      [[ -f $d/grobs.tsv ]] || continue
      awk -F "\t" -v d="$d" '"'"'$2 ~ /^(RehearsalMark|TextMark|SegnoMark|CodaMark|SectionLabel|MetronomeMark|CaesuraScript|BreathingSign)$/ && !seen[$1]++ { print d "\t" $0 }'"'"' "$d/grobs.tsv"
    done >evidence/marks.tsv
  fi' 2>&1 | tee evidence/scan.log
files=()
for piece in "${pieces[@]}"; do
  for f in "build/logs/$piece.log" "build/meta/$piece.scm" "build/ly/$piece"; do
    [[ -e $f ]] && files+=("$f")
  done
done
tar --create --gzip --file=evidence.tgz evidence "${files[@]}"
if [[ -d scan ]]; then tar --create --gzip --file=raw.tgz scan; else : >raw.tgz; fi
if [[ -d colored ]]; then
  tar --create --file=pdfs.tar --exclude='*.mid' --exclude='*.midi' --exclude='*.header' --exclude='real-*.pdf' allpdf colored
else
  tar --create --file=pdfs.tar allpdf
fi
