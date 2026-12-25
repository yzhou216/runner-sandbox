#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: engrave.sh NAME
#
# From mutopia/2026-12-24-review-1181b, with commits from series.bundle.
#
# Engraves the job NAME of jobs.json in the clone of the project in the
# current directory: checks out its commit, applies its patches (files of
# patches/, with git apply), and runs make pieces for its pieces with the
# build of that tree and LilyPond 2.26.0 of its flake, in the C locale as
# CI, on both papers.  With convert, it first converts the pieces and
# applies the hand edits of their update (convert-only.sh, post patches,
# postpy scripts).
# wrap.sh labels each run and runs it again in color
# for scan.py.  Writes evidence/ (small) and raw.tar (scan rows).
set -o errexit -o nounset -o pipefail
name=$1
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
job=$(jq --exit-status --arg n "$name" '.[] | select(.name == $n)' "$here/jobs.json")
commit=$(jq --raw-output .commit <<<"$job")
mapfile -t patches < <(jq --raw-output '.patches // [] | .[]' <<<"$job")
mapfile -t pieces < <(jq --raw-output '.pieces[]' <<<"$job")
color=$(jq --raw-output 'if .color == false then "false" else "true" end' <<<"$job")
convert=$(jq --raw-output 'if .convert == true then "true" else "false" end' <<<"$job")
mapfile -t post < <(jq --raw-output '.post // [] | .[]' <<<"$job")
mapfile -t postpy < <(jq --raw-output '.postpy // [] | .[]' <<<"$job")
mkdir -p evidence
git config user.name sandbox
git config user.email sandbox@example.org
# Commits that are not on GitHub come from series.bundle, whose
# prerequisites are fetched first
if [[ -f $here/series.bundle ]]; then
  for p in $(awk '/^$/ { exit } /^-/ { print substr($1, 2) }' "$here/series.bundle"); do
    git fetch --quiet --depth=1 origin "$p"
  done
  git fetch --quiet "$here/series.bundle" 'refs/*:refs/bundle/*'
fi
git cat-file -e "$commit^{commit}" 2>/dev/null || git fetch --quiet --depth=1 origin "$commit"
git checkout --quiet --detach "$commit"
{
  git log -1 --format='checkout %H %s'
  for p in "${patches[@]}"; do
    git apply --index "$here/patches/$p"
    git commit --quiet --message="variant patch $p"
    printf 'applied %s\n' "$p"
  done
} | tee evidence/tree.txt
for p in "${pieces[@]}"; do find "ftp/$p" -xtype l -print -delete; done
# Commit + update: convert each piece as the build does (convert-only.sh),
# apply the hand edits of the update (post patches, made with diff -w
# against the converted parent of the update) ignoring whitespace, and
# format the pieces with nix fmt, as the update commits do
if [[ $convert == true ]]; then
  for p in "${pieces[@]}"; do
    nix develop --command bash "$here/convert-only.sh" "ftp/$p" 2>&1 | tail -n 20 | tee --append evidence/tree.txt
  done
  for p in "${post[@]}"; do
    if patch --strip=1 --ignore-whitespace --forward --no-backup-if-mismatch --reject-file=/dev/null <"$here/patches/$p" 2>&1 | tee --append evidence/tree.txt; then
      printf 'applied after conversion %s\n' "$p" | tee --append evidence/tree.txt
    else
      printf 'PATCH FAILED %s\n' "$p" | tee --append evidence/tree.txt
      exit 1
    fi
  done
  # Hand edits that a patch cannot make where the context differs
  # between commits (post-keile.py), on the .ly files of the pieces
  for s in "${postpy[@]}"; do
    for p in "${pieces[@]}"; do
      find "ftp/$p" -name '*.ly' -print0 | sort --zero-terminated |
        xargs --null python3 -I "$here/$s" 2>&1 | tee --append evidence/tree.txt
      [[ ${PIPESTATUS[2]} == 0 ]] || { printf 'POSTPY FAILED %s\n' "$s" | tee --append evidence/tree.txt; exit 1; }
    done
  done
  for p in "${pieces[@]}"; do nix fmt -- "ftp/$p" 2>&1 | tail -n 2 | tee --append evidence/tree.txt; done
  git add --all && git commit --quiet --message="converted"
  git diff --stat HEAD~1 HEAD | tail -n 5 | tee --append evidence/tree.txt
  git diff HEAD~1 HEAD | sha256sum | tee --append evidence/tree.txt
fi
printf '%s\n' "${pieces[@]}" >evidence/pieces.txt
export COLLIDE_SCM=$here/color.scm
if [[ $color == true ]]; then export COLLIDE_DIR=$PWD/colored; fi
# shellcheck disable=SC2016
LC_ALL=C LANG=C PIECES="${pieces[*]}" HERE=$here nix develop --command bash -c '
  export LC_ALL=C LANG=C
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
find allpdf -name '*.pdf' | sort >evidence/pdfs.txt
PY='(builtins.getFlake "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf p.shapely p.numpy p.fonttools])'
HERE=$here nix shell --impure --expr "$PY" --command bash -c '
  set -o errexit -o nounset -o pipefail
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$HERE/gaps.py" >evidence/gaps.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$HERE/pagehash.py" >evidence/pages.txt
  mkdir -p scan
  if [[ -d colored ]]; then
    start=$SECONDS
    i=0
    find colored -mindepth 3 -maxdepth 3 -type d | sort | while IFS= read -r d; do
      i=$((i + 1)); printf "%s\0%s\0" "scan/$i.tsv" "$d"
    done | xargs --null --no-run-if-empty --max-args=2 --max-procs="$(nproc)" python3 -I "$HERE/scan.py"
    printf "scan took %s s\n" "$((SECONDS - start))"
    python3 -I "$HERE/classify.py" evidence/classified scan/*.tsv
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
    # Bar numbers by input location (color.scm)
    find colored -name grobs.tsv.bars -exec cat {} + | sort -u >evidence/bars.tsv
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
