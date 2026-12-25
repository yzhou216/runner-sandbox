#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
# Usage: engrave.sh OUT
# Run in the dev shell of the MutopiaProject checkout.  Engraves the three
# pieces at the base and at each commit of the pull request with the
# engrave-piece.sh of that commit, then the scratch pieces at the head.
set -o errexit -o nounset -o pipefail -o xtrace
out=$(realpath "$1")
mkdir -p "$out"
export LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
printf 'lilypond %s\n' "$LILYPOND_VERSION" >"$out/versions.txt"
pieces=(MozartWA/KV299/Mozart-Concerto ElgarE/there-is-sweet-music WadeJF/adeste)
commits=(d3de81b29 81ae0a181 41ae3c15d b8cb8e8c6 1547ed0e8)
for c in "${commits[@]}"; do
  git worktree add --detach "$out/src/$c" "$c" >/dev/null
  for p in "${pieces[@]}"; do
    (cd "$out/src/$c" && build-aux/engrave-piece.sh "$p" "$out/res/$c/dist/$p" "$out/res/$c/meta/$p.scm" "$out/res/$c/log/$p.log" "$out/res/$c/ly/$p")
    printf '%s %s %s\n' "$c" "$p" "$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$out/res/$c/meta/$p.scm")" >>"$out/status.txt"
  done
done
# Comparison of each pair of states, by file, with the members of zips
cmp_states() {
  local a=$1 b=$2 p=$3 f
  printf '== %s %s -> %s\n' "$p" "$a" "$b"
  for f in $( (cd "$out/res/$a/dist/$p" && ls; cd "$out/res/$b/dist/$p" && ls) | sort -u); do
    if cmp -s "$out/res/$a/dist/$p/$f" "$out/res/$b/dist/$p/$f"; then
      printf '  same %s\n' "$f"
    else
      printf '  DIFF %s\n' "$f"
      case $f in
        *.zip)
          diff <(cd "$out/res/$a/dist/$p" && unzip -Z1 "$f" | sort) <(cd "$out/res/$b/dist/$p" && unzip -Z1 "$f" | sort) | sed 's/^/    /' || true
          rm -rf "$out/z1" "$out/z2"; mkdir -p "$out/z1" "$out/z2"
          (cd "$out/z1" && unzip -q "$out/res/$a/dist/$p/$f"); (cd "$out/z2" && unzip -q "$out/res/$b/dist/$p/$f")
          diff -r "$out/z1" "$out/z2" | head -80 | sed 's/^/    /' || true ;;
      esac
    fi
  done
  diff <(sed '/^ (seconds/d' "$out/res/$a/meta/$p.scm") <(sed '/^ (seconds/d' "$out/res/$b/meta/$p.scm") | sed 's/^/  meta /' || true
  diff "$out/res/$a/log/$p.log" "$out/res/$b/log/$p.log" | sed 's/^/  log /' || true
}
{
  cmp_states d3de81b29 81ae0a181 MozartWA/KV299/Mozart-Concerto
  cmp_states 81ae0a181 41ae3c15d ElgarE/there-is-sweet-music
  cmp_states 41ae3c15d b8cb8e8c6 WadeJF/adeste
  for p in "${pieces[@]}"; do cmp_states b8cb8e8c6 1547ed0e8 "$p"; done
  for p in "${pieces[@]}"; do cmp_states d3de81b29 1547ed0e8 "$p"; done
} >"$out/compare.txt" 2>&1
# Scratch pieces at the head
h=$out/src/1547ed0e8
mk() {
  mkdir -p "$h/ftp/TestA/$1"
  printf '%s' "$2" >"$h/ftp/TestA/$1/$1.ly"
}
mk eqnext-composer '\version "2.26.0"
\header {
  title = "T"
  composer = "Someone"
  mutopiacomposer
    = "NoSuchKeyE"
}
{ c'"'"'4 }
'
mk eqnext-catalog '\version "2.26.0"
\header {
  title = "T"
  mutopiacomposer
    = "NoSuchKeyE"
}
{ c'"'"'4 }
'
mk blockbetween-composer '\version "2.26.0"
\header {
  title = "T"
  composer = "Someone"
  mutopiacomposer %{ c %} = #"NoSuchKeyA"
}
{ c'"'"'4 }
'
mk blockbetween-known '\version "2.26.0"
\header {
  title = "T"
  composer = "Someone"
  mutopiacomposer %{ c %} = #"BachJS"
}
{ c'"'"'4 }
'
mk blockbetween-catalog '\version "2.26.0"
\header {
  title = "T"
  mutopiacomposer %{ c %} = #"NoSuchKeyA"
}
{ c'"'"'4 }
'
for t in eqnext-composer eqnext-catalog blockbetween-composer blockbetween-known blockbetween-catalog; do
  (cd "$h" && build-aux/engrave-piece.sh "TestA/$t" "$out/scratch/dist/$t" "$out/scratch/meta/$t.scm" "$out/scratch/log/$t.log" "$out/scratch/ly/$t")
  {
    printf '== %s\n' "$t"
    cat "$h/ftp/TestA/$t/$t.ly"
    printf -- '-- meta\n'; cat "$out/scratch/meta/$t.scm"
    printf -- '-- log\n'; cat "$out/scratch/log/$t.log"
    printf -- '-- files\n'; ls "$out/scratch/dist/$t" 2>/dev/null || true
  } >>"$out/scratch.txt"
done
rm -rf "$out/z1" "$out/z2"
