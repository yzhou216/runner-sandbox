#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: reproduce.sh LIST OUTDIR
#
# For each line "SHA PIECE" of LIST, an update commit of the pull request
# and its piece directory under ftp/, checks out the parent of SHA,
# converts the piece in place as convert_tree of
# build-aux/engrave-piece.sh does (convert-ly --edit of LilyPond 2.26.0 of
# the flake, each file from its version, or from the lowest version of the
# piece with --no-version), runs nix fmt on the piece, and writes to
# OUTDIR/SHORT.diff what SHA has beyond that (git diff from the
# reproduction to SHA), OUTDIR/SHORT.versions the version of each file,
# and OUTDIR/SHORT.log the messages of convert-ly and nix fmt.
set -o errexit -o nounset -o pipefail
list=$1 out=$2
mkdir -p "$out"
git config user.name sandbox
git config user.email sandbox@example.org
while read -r sha piece; do
  [[ -n $sha ]] || continue
  short=${sha:0:9}
  git checkout --quiet --force --detach "$sha^"
  git clean -fdq
  dir=ftp/$piece
  # shellcheck disable=SC2016
  DIR=$dir VERSIONS=$out/$short.versions nix develop --command bash -c '
    set -o errexit -o nounset -o pipefail
    source build-aux/piece-files.sh
    series=2.26
    { lilypond --version | head -n 1; convert-ly --version | head -n 1; } || true
    declared=$(versions_of "$DIR")
    lowest=$(head -n 1 <<<"$declared")
    highest=$(tail -n 1 <<<"$declared")
    printf "series %s lowest %s highest %s\n" "$series" "$lowest" "$highest" >"$VERSIONS"
    if [[ $(series_of "$lowest") != "$series" || $(series_of "$highest") != "$series" ]]; then
      while IFS= read -r file; do
        version=$(version_of "$file")
        from=()
        if [[ -z $version ]]; then
          version=$lowest
          from=(--from="$lowest" --no-version)
        fi
        printf "%s\t%s\t%s\n" "$file" "$(version_of "$file")" "${from[*]}" >>"$VERSIONS"
        if [[ $(series_of "$version") != "$series" ]]; then
          convert-ly --loglevel=WARN --edit "${from[@]}" "$file" </dev/null || printf "convert-ly failed on %s\n" "$file"
          rm --force -- "$file~"
        fi
      done < <(sources_under "$DIR")
    fi' >"$out/$short.log" 2>&1
  nix fmt -- "$dir" >>"$out/$short.log" 2>&1 || printf 'nix fmt failed\n' >>"$out/$short.log"
  git add --all -- "$dir"
  git diff --cached --stat "$sha" -- "$dir" | tail -n 1 >"$out/$short.stat" || true
  git diff --cached -R "$sha" -- "$dir" >"$out/$short.diff" || true
  git reset --quiet --hard
  git clean -fdq
  printf '%s %s: %s\n' "$short" "$piece" "$(cat "$out/$short.stat")"
done <"$list"
