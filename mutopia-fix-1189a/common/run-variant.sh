#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: run-variant.sh DIR NAME
#
# Engraves the variant NAME of DIR/jobs.json in the clone of the project
# in the current directory, with the build of the variant's tree and
# LilyPond 2.26.0 of its flake, and writes the evidence to evidence/:
#   tree.txt       the commit and the patches applied
#   make.log       output of make pieces, check-pieces, and check-glyphs
#   warnings.txt   status of each piece and its messages, counted, by run
#                  (paper size and file), from the labelled logs
#   pages.txt      page count, page size, and a hash of each rendered page
#   gaps.txt       compressed pages (gaps.py), overfull.txt ink outside
#                  the page (overfull.py), staffsize.txt staff sizes
#   midi/PIECE/FILE.notes   onset and pitch of every MIDI note
#   compare/       MIDI against mutopiaproject.org, if the job asks
#
# A job is {"name", "base" (commit of the project), "patches" (files of
# DIR applied in order: an mbox from git format-patch with git am, any
# other file with git apply), "pieces" (paths under ftp/), "locale"
# (default C, as the Nix sandbox of CI), "published" (true to compare the
# MIDI with mutopiaproject.org), "merge" (a branch of the project to check
# out and merge the patched tree into), "take" (paths that the merge takes
# from the patched tree, for a branch that holds an older version of the
# patches), "check" (true to run make pieces and then make --keep-going
# check, as CI does, instead of make pieces, check-pieces, and
# check-glyphs, with the status of the check in evidence/check.txt)}.
set -o errexit -o nounset -o pipefail
dir=$1 name=$2
common=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
job=$(jq --exit-status --arg n "$name" '.[] | select(.name == $n)' "$dir/jobs.json")
base=$(jq --raw-output .base <<<"$job")
locale=$(jq --raw-output '.locale // "C"' <<<"$job")
mapfile -t patches < <(jq --raw-output '.patches // [] | .[]' <<<"$job")
mapfile -t pieces < <(jq --raw-output '.pieces[]' <<<"$job")
published=$(jq --raw-output '.published // false' <<<"$job")
merge=$(jq --raw-output '.merge // empty' <<<"$job")
check=$(jq --raw-output '.check // false' <<<"$job")
mapfile -t take < <(jq --raw-output '.take // [] | .[]' <<<"$job")
mkdir -p evidence
git config user.name sandbox
git config user.email sandbox@example.org
git fetch --quiet --depth=1 origin "$base"
git checkout --quiet --detach "$base"
{
  git log -1 --format='checkout %H %s'
  for p in "${patches[@]}"; do
    if head -c 5 "$dir/$p" | grep --quiet '^From '; then
      git am --quiet --keep-cr "$dir/$p"
    else
      git apply --index "$dir/$p"
      git commit --quiet --message="variant patch $p"
    fi
    printf 'applied %s\n' "$p"
  done
  git log --format='%h %s' "$base..HEAD"
  if [[ -n $merge ]]; then
    tip=$(git rev-parse HEAD)
    git fetch --quiet --deepen=3000 origin "$base"
    git fetch --quiet --depth=3000 origin "$merge"
    git checkout --quiet --detach FETCH_HEAD
    into=$(git rev-parse HEAD)
    if ((${#take[@]} == 0)); then
      git merge --quiet --no-edit --message="merge variant into $merge" "$tip"
    else
      git merge --quiet --no-commit --no-ff "$tip" >/dev/null 2>&1 || true
      git restore --source="$tip" --staged --worktree -- "${take[@]}"
      git diff --quiet "$tip" -- "${take[@]}" && printf 'taken paths match the patched tree\n'
      excl=()
      for t in "${take[@]}"; do excl+=(":(exclude)$t"); done
      printf 'other paths changed from %s: %s\n' "$merge" "$(git diff --name-only "$into" -- . "${excl[@]}" | wc -l)"
      git diff --name-only --diff-filter=U | sed 's/^/unresolved /'
      git commit --quiet --no-edit --message="merge variant into $merge"
    fi
    printf 'merged into %s at %s: %s\n' "$merge" "$into" "$(git rev-parse HEAD)"
    git log -1 --format='%P' HEAD
  fi
} | tee evidence/tree.txt
for p in "${pieces[@]}"; do find "ftp/$p" -xtype l -print -delete; done
printf '%s\n' "${pieces[@]}" >evidence/pieces.txt
pieces_under=${pieces[*]}
# shellcheck disable=SC2016
LOCALE_ALL=$locale LC_ALL=$locale LANG=$locale PIECES=$pieces_under CHECK=$check nix develop --command bash -c '
  export LC_ALL=$LOCALE_ALL LANG=$LOCALE_ALL
  locale | head -n 2
  lilypond --version | head -n 1
  if [[ $CHECK == true ]]; then
    # The engraving and the check as CI runs them, without the labelling
    # wrapper of lilypond
    make --keep-going --jobs="$(nproc)" PIECES_UNDER="$PIECES" pieces || true
    status=0
    make --keep-going check PIECES_UNDER="$PIECES" || status=$?
    printf "make --keep-going check %s\n" "$status" | tee evidence/check.txt
    exit 0
  fi
  real=$(command -v lilypond)
  mkdir -p "$RUNNER_TEMP/wrap"
  cat >"$RUNNER_TEMP/wrap/lilypond" <<WRAP
#!/usr/bin/env bash
paper=default
for arg in "\$@"; do
  case \$arg in --define-default=paper-size=*) paper=\${arg#--define-default=paper-size=} ;; esac
done
[[ \$# -eq 0 || \${1:-} == --version ]] || printf "### run paper=%s file=%s\n" "\$paper" "\${@: -1}" >&2
exec $real "\$@"
WRAP
  chmod +x "$RUNNER_TEMP/wrap/lilypond"
  export PATH=$RUNNER_TEMP/wrap:$PATH
  make --keep-going --jobs="$(nproc)" PIECES_UNDER="$PIECES" pieces || true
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
      { grep -E 'warning:|error:|Error|Assertion|compress|Wrong|Throw|cannot|Improbable|insane' || true; } |
      sed -E 's|file=[^ ]*/|file=|; s|[^ :]*/tmp[.][^/ ]*/ly/|ly/|g' | sort | uniq -c
  fi
done >evidence/warnings.txt
mkdir -p allpdf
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
  mkdir -p "evidence/midi/$piece" mids
  for z in "dist/ftp/$piece"/*-mids.zip; do
    [[ -e $z ]] || continue
    python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$z" "mids/$piece"
  done
  for f in "dist/ftp/$piece"/*.mid; do
    [[ -e $f ]] || continue
    mkdir -p "mids/$piece"; cp -- "$f" "mids/$piece/"
  done
  if [[ -d mids/$piece ]]; then
    while IFS= read -r -d '' m; do
      rel=${m#"mids/$piece/"}
      mkdir -p "evidence/midi/$piece/$(dirname -- "$rel")"
      python3 -I "$common/midi-notes.py" "$m" >"evidence/midi/$piece/$rel.notes" || true
    done < <(find "mids/$piece" -name '*.mid' -print0)
  fi
done
find allpdf -name '*.pdf' | sort >evidence/pdfs.txt
PDFPY='(builtins.getFlake "nixpkgs").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf])'
COMMON=$common nix shell --impure --expr "$PDFPY" --command bash -c '
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$COMMON/gaps.py" >evidence/gaps.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$COMMON/overfull.py" >evidence/overfull.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$COMMON/staffsize.py" "$COMMON/gaps.py" >evidence/staffsize.txt
  xargs --no-run-if-empty --arg-file=evidence/pdfs.txt python3 -I "$COMMON/pagehash.py" >evidence/pages.txt' || true
if [[ $published == true ]]; then
  bash "$common/download-midi.sh" evidence/pieces.txt published || true
  python3 -I "$common/compare.py" published dist/ftp evidence/pieces.txt evidence/compare || true
fi
files=()
for piece in "${pieces[@]}"; do
  for f in "dist/ftp/$piece" "build/logs/$piece.log" "build/meta/$piece.scm"; do
    [[ -e $f ]] && files+=("$f")
  done
done
tar --create --file=evidence.tar evidence "${files[@]}"
