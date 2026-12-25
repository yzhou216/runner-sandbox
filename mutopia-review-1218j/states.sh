#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Engraves the pieces of each state with the build of that state and
# compares the outputs of each pair of states.  Run in the MutopiaProject
# checkout inside nix develop; OUT is an absolute directory.
set -o errexit -o nounset -o pipefail
out=$1
mozart=MozartWA/KV299/Mozart-Concerto
elgar=ElgarE/there-is-sweet-music
wade=WadeJF/adeste
chopin=ChopinFF/O18/chopin-waltz-op18
base=d3de81b29086be3399c10c38981746f092b582c2
c1=81ae0a181bca4c086cbe47ef6dd8103c6894a05d
c2=41ae3c15d7587a131b7b1f5869a6ad627c8daca5
c3=b8cb8e8c608679d80740337d85729ce1fd6e9092
head=1547ed0e8bab8a857e43d8c3daefe73f44462f50
master=6cf8b654c687601ac4d1142184ace165f72d8cb8

git config user.name sandbox
git config user.email sandbox@example.invalid
git checkout --quiet -B rebased "$master"
git cherry-pick "$base..$head" >/dev/null
git log --oneline "$master..rebased" | tee "$out/rebased-log.txt"
rebased=$(git rev-parse rebased)

engrave() {
  local state=$1 sha=$2
  shift 2
  git checkout --quiet --detach "$sha"
  mkdir -p "$out/$state"
  set +e
  make --keep-going pieces check-pieces check-glyphs check-composers \
    BUILD="$out/$state/build" DIST="$out/$state/dist" PIECES_UNDER="$*" \
    >"$out/$state/make.log" 2>&1
  echo "make exit $?" >>"$out/$state/make.log"
  set -e
  printf '%s %s: ' "$state" "$sha"
  for p in "$@"; do
    printf '%s=%s ' "$p" "$(sed --quiet 's/^ (status \. \([a-z]*\))$/\1/p' "$out/$state/build/meta/$p.scm")"
  done
  tail -n 1 "$out/$state/make.log"
}

engrave base "$base" "$mozart" "$elgar" "$wade"
engrave c1 "$c1" "$mozart" "$elgar" "$wade"
engrave c2 "$c2" "$elgar" "$wade"
engrave c3 "$c3" "$wade"
engrave head "$head" "$mozart" "$elgar" "$wade"
engrave master "$master" "$mozart" "$elgar" "$wade" "$chopin"
engrave rebased "$rebased" "$mozart" "$elgar" "$wade" "$chopin"

# Full make check at the head and the rebased head for these pieces
for state in head rebased; do
  sha=$head
  [[ $state == head ]] || sha=$rebased
  git checkout --quiet --detach "$sha"
  pieces="$mozart $elgar $wade"
  [[ $state == head ]] || pieces="$pieces $chopin"
  set +e
  make --keep-going check BUILD="$out/$state/build" DIST="$out/$state/dist" \
    PIECES_UNDER="$pieces" >"$out/$state/check.log" 2>&1
  echo "check $state exit $?"
  set -e
  tail -n 20 "$out/$state/check.log"
done

# Files of OLD and NEW states for PIECE, compared byte for byte, and the
# contents of differing zips
compare() {
  local old=$1 new=$2 p=$3 a b f
  a=$out/$old/dist/ftp/$p
  b=$out/$new/dist/ftp/$p
  echo "== $p: $old -> $new"
  diff <(cd "$a" && ls) <(cd "$b" && ls) || true
  for f in $(cd "$a" && ls); do
    if cmp --silent "$a/$f" "$b/$f"; then
      echo "same $f"
    else
      echo "DIFF $f"
      case $f in
        *.zip)
          mkdir -p "$out/z/$old" "$out/z/$new"
          rm -rf "${out:?}/z/$old/x" "${out:?}/z/$new/x"
          unzip -q -d "$out/z/$old/x" "$a/$f"
          unzip -q -d "$out/z/$new/x" "$b/$f"
          diff -r "$out/z/$old/x" "$out/z/$new/x" | head -60 || true
          ;;
      esac
    fi
  done
  diff <(grep -v '^ (seconds' "$out/$old/build/meta/$p.scm") <(grep -v '^ (seconds' "$out/$new/build/meta/$p.scm") || true
  if diff <(sed --regexp-extended "s|/tmp[^/]*/|/T/|g; s|_temp/[^/]*/[^/]*/|T/|g" "$out/$old/build/logs/$p.log") <(sed --regexp-extended "s|/tmp[^/]*/|/T/|g; s|_temp/[^/]*/[^/]*/|T/|g" "$out/$new/build/logs/$p.log"); then echo "same log"; fi
}

{
  compare base c1 "$mozart"
  compare c1 c2 "$elgar"
  compare c2 c3 "$wade"
  for p in "$mozart" "$elgar" "$wade"; do compare base head "$p"; done
  for p in "$mozart" "$elgar" "$wade"; do compare master rebased "$p"; done
  for p in "$mozart" "$elgar" "$wade"; do compare head rebased "$p"; done
  compare master rebased "$chopin"
} >"$out/compare.txt" 2>&1
cat "$out/compare.txt"
for s in base head master rebased; do
  for f in "$out/$s"/build/logs/*/*/*.log "$out/$s"/build/logs/*/*/*/*.log; do
    [[ -f $f ]] && echo "$s ${f#"$out/$s/build/logs/"}: $(grep --count 'warning' "$f") warnings"
  done
done
