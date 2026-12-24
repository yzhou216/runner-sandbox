#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: edge.sh OUTDIR [CASE]...
#
# Runs build-aux/engrave-piece.sh of the checkout in the current directory
# on scratch pieces under ftp/Zz, one per case, and writes for each case
# its exit status, the status line of its metadata, and its log to
# OUTDIR/CASE.txt, with a summary in OUTDIR/summary.txt.  Given cases, it
# runs only those, and skips the failure of Guile and the stamps.  Run it
# in the shell of nix develop.
set -o nounset -o pipefail

out=$(realpath -m -- "$1")
shift
only=("$@")
mkdir -p -- "$out"
export LILYPOND_VERSION
LILYPOND_VERSION=$(lilypond --version | sed --quiet --regexp-extended '1s/^GNU LilyPond ([0-9][0-9.]*).*/\1/p')
printf 'lilypond %s, commit %s\n' "$LILYPOND_VERSION" "$(git rev-parse HEAD)" >"$out/summary.txt"

score='\score { { c'"'"'1 } \layout { } }'

# Piece CASE with the files given as NAME=CONTENT pairs
mk() {
  local case=$1 file
  shift
  rm -rf -- "ftp/Zz/$case"
  mkdir -p -- "ftp/Zz/$case"
  for file in "$@"; do
    mkdir -p -- "$(dirname -- "ftp/Zz/$case/${file%%=*}")"
    printf '%s' "${file#*=}" >"ftp/Zz/$case/${file%%=*}"
  done
}

# Engraving of CASE, with what it gives
run() {
  local case=$1 rc meta
  meta=build-edge/meta/Zz/$case.scm
  rm -rf -- "build-edge/out/Zz/$case" "$meta" "build-edge/logs/Zz/$case.log"
  build-aux/engrave-piece.sh "Zz/$case" "build-edge/out/Zz/$case" "$meta" \
    "build-edge/logs/Zz/$case.log" "build-edge/ly/Zz/$case" >"$out/$case.stdout" 2>&1
  rc=$?
  {
    printf 'exit %s\n' "$rc"
    if [[ -f $meta ]]; then
      grep --max-count=1 '(status' "$meta"
    else
      printf 'no metadata\n'
    fi
    printf -- '--- log\n'
    cat -- "build-edge/logs/Zz/$case.log" 2>/dev/null
    printf -- '--- stdout\n'
    cat -- "$out/$case.stdout"
    printf -- '--- files\n'
    find "ftp/Zz/$case" -type f -printf '%P\n' | sort
    if [[ -d build-edge/out/Zz/$case ]]; then
      printf -- '--- published\n'
      ls -- "build-edge/out/Zz/$case"
      if [[ -f build-edge/out/Zz/$case/$case.ly ]]; then
        grep -n -E 'composer' "build-edge/out/Zz/$case/$case.ly"
      fi
    fi
  } >"$out/$case.txt"
  printf '%-28s exit %s %s | %s\n' "$case" "$rc" \
    "$(grep --max-count=1 -o '(status . [a-z]*)' "$meta" 2>/dev/null || printf 'no-meta')" \
    "$(tr '\n' ' ' <"build-edge/logs/Zz/$case.log" 2>/dev/null | cut -c1-160)" >>"$out/summary.txt"
}

head='\version "2.26.0"
'

# Fail cases
mk e01-composer-unknown "e01-composer-unknown.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"NoSuchKey\" }
${score}
"
mk e02-catalog-unknown "e02-catalog-unknown.ly=${head}\\header { mutopiacomposer = \"NoSuchKey\" }
${score}
"
mk e03-after-block "e03-after-block.ly=${head}\\header { composer = \"Someone\"
  %{ c %} mutopiacomposer = \"NoSuchKey\" }
${score}
"
mk e04-hash "e04-hash.ly=${head}\\header { composer = \"Someone\"
  mutopiacomposer = #\"NoSuchKey\" }
${score}
"
mk e05-two-on-line "e05-two-on-line.ly=${head}\\header { composer = \"Someone\"
  mutopiacomposer = \"NoSuchKey\" mutopiacomposer = \"BachJS\" }
${score}
"
mk e06-spaces "e06-spaces.ly=${head}\\include \"my file.ily\"
\\header { composer = \"Someone\" }
${score}
" "my file.ily=\\header { mutopiacomposer = \"No Such Key\" }
"
mk e07-scheme-comment "e07-scheme-comment.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\" }
#(begin ; mutopiacomposer = \"NoSuchKey\"
  #t)
${score}
"
mk e08-nested "e08-nested-lys/e08-nested.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\" }
${score}
" "e08-nested-lys/inc/deep/h.ily=\\header { mutopiacomposer = \"NoSuchKey\" }
"
mk e09-unclosed-block-other-file "a.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\" }
${score}
%{ open
" "b.ily=mutopiacomposer = \"NoSuchKey\"
"
mk e10-crlf "e10-crlf.ly=${head//$'\n'/$'\r\n'}\\header { composer = \"Someone\"
  mutopiacomposer = \"NoSuchKey\"
}
${score}
"
mk e11-empty "e11-empty.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"\" }
${score}
"
mk e12-old-version "e12-old-version.ly=\\version \"2.18.2\"
\\header { composer = \"Someone\" mutopiacomposer = \"NoSuchKey\" }
\\score { { c'1 } \\layout { } }
"
mk e13-brace "e13-brace.ly=${head}\\header{composer = \"Someone\"}\\header{mutopiacomposer=\"NoSuchKey\"}
${score}
"
mk e14-tab "e14-tab.ly=${head}\\header { composer = \"Someone\"
	mutopiacomposer	=	\"NoSuchKey\" }
${score}
"
# Pass cases
mk p01-known "p01-known.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\" }
${score}
"
mk p02-known-hash "p02-known-hash.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = #\"BachJS\" }
${score}
"
mk p03-line-comment "p03-line-comment.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\"
  % mutopiacomposer = \"NoSuchKey\"
}
${score}
"
mk p04-after-code "p04-after-code.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\"
  title = \"T\" % mutopiacomposer = \"NoSuchKey\"
}
${score}
"
mk p05-block-lines "p05-block-lines.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\"
%{
  mutopiacomposer = \"NoSuchKey\"
%}
}
${score}
"
mk p06-block-before-known "p06-block-before-known.ly=${head}\\header { composer = \"Someone\"
  %{ mutopiacomposer = \"NoSuchKey\" %} mutopiacomposer = \"BachJS\"
}
${score}
"
mk p07-percent-in-string "p07-percent-in-string.ly=${head}\\header { composer = \"Someone\"
  subtitle = \"100%\" mutopiacomposer = \"NoSuchKey\"
}
${score}
"
mk p08-next-line "p08-next-line.ly=${head}\\header { composer = \"Someone\"
  mutopiacomposer =
    \"NoSuchKey\"
}
${score}
"
mk p09-catalog-known "p09-catalog-known.ly=${head}\\header {
  mutopiacomposer = \"BachJS\"
}
${score}
"
mk p10-hidden "p10-hidden.ly=${head}\\header { composer = \"Someone\" mutopiacomposer = \"BachJS\" }
${score}
" ".hidden.ly=mutopiacomposer = \"NoSuchKey\"
"
# Rule of the published source
mk r01-hash-no-composer "r01-hash-no-composer.ly=${head}\\header {
  mutopiacomposer = #\"BachJS\"
}
${score}
"

if ((${#only[@]} > 0)); then
  for case in "${only[@]}"; do
    run "$case"
  done
  exit 0
fi
for dir in ftp/Zz/*/; do
  run "$(basename -- "$dir")"
done

# Failure of Guile: a copy of the checkout whose catalog does not load
g=$(mktemp -d)/g
mkdir -p "$g/ftp"
cp -r build-aux catalog "$g/"
cp -r ftp/Zz "$g/ftp/"
printf '(\n' >>"$g/catalog/composers.scm"
(
  cd "$g" || exit 1
  rm -rf build-edge
  build-aux/engrave-piece.sh Zz/p01-known build-edge/out/Zz/p01-known build-edge/meta/Zz/p01-known.scm \
    build-edge/logs/Zz/p01-known.log build-edge/ly/Zz/p01-known >"$out/guile-failure.stdout" 2>&1
  rc=$?
  {
    printf 'exit %s\n' "$rc"
    ls -R build-edge 2>&1
    printf -- '--- log\n'
    cat build-edge/logs/Zz/p01-known.log 2>&1
    printf -- '--- stdout\n'
    cat "$out/guile-failure.stdout"
  } >"$out/guile-failure.txt"
  printf '%-28s exit %s %s\n' guile-failure "$rc" \
    "$([[ -f build-edge/meta/Zz/p01-known.scm ]] && printf 'meta written' || printf 'no metadata')" >>"$out/summary.txt"
)

# Stamps of the scratch pieces, from list-pieces.sh
LILYPOND_HASH=x build-aux/list-pieces.sh build-edge/stamps >/dev/null 2>"$out/list-pieces.stderr"
printf 'list-pieces exit %s\n' "$?" >>"$out/summary.txt"
grep --with-filename '^composer ' build-edge/stamps/Zz/*.stamp >"$out/stamps.txt" || true
cat "$out/stamps.txt" >>"$out/summary.txt"
