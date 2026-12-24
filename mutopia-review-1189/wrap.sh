#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: wrap.sh DIR
#
# Writes DIR/lilypond, a lilypond for the PATH of the build that labels
# each run in the log of the piece ("### run paper=... file=...") and runs
# the real lilypond with the arguments of the build.  If COLLIDE_DIR is
# set, it then runs LilyPond again with the same arguments, without the
# preview, with color.scm (COLLIDE_SCM), and with the output in
# COLLIDE_DIR/NAME/TAG/OUTPUT/, where the table of grobs goes as
# grobs.tsv, the messages as log.txt, and copies of the PDFs of the plain
# run as real-*.pdf.
set -o errexit -o nounset -o pipefail
dir=$1
real=$(command -v lilypond)
mkdir -p "$dir"
cat >"$dir/lilypond" <<WRAP
#!/usr/bin/env bash
real=$real
WRAP
cat >>"$dir/lilypond" <<'WRAP'
if [[ $# -eq 0 || ${1:-} == --version || ${1:-} == -v ]]; then exec "$real" "$@"; fi
paper=default out=
for arg in "$@"; do
  case $arg in
    --define-default=paper-size=*) paper=${arg#--define-default=paper-size=} ;;
    --output=*) out=${arg#--output=} ;;
  esac
done
printf '### run paper=%s file=%s\n' "$paper" "${@: -1}" >&2
status=0
"$real" "$@" || status=$?
if [[ -n ${COLLIDE_DIR:-} && -n $out ]]; then
  name=$(sed -E 's#^.*/ly/([^/]+)(/.*)?$#\1#' <<<"$PWD")
  tag=$(basename -- "$(dirname -- "$out")")
  base=$(basename -- "$out")
  side=$COLLIDE_DIR/$name/$tag/$base
  mkdir -p "$side"
  args=()
  for arg in "$@"; do
    case $arg in
      --output=*) args+=("--output=$side/$base") ;;
      --define-default=preview) ;;
      *) args+=("$arg") ;;
    esac
  done
  printf '%s\n' "$PWD" "${@: -1}" >"$side/run.txt"
  COLLIDE_TABLE=$side/grobs.tsv "$real" --evaluate="$(cat "$COLLIDE_SCM")" "${args[@]}" >"$side/log.txt" 2>&1 ||
    { printf 'colored pass failed\n'; tail -n 30 "$side/log.txt" | sed 's/^/  tail: /'; } >>"$side/log.txt"
  for f in "$side"/*.pdf; do
    [[ -e $f ]] || continue
    g=$(dirname -- "$out")/$(basename -- "$f")
    [[ ! -e $g ]] || cp -- "$g" "$side/real-$(basename -- "$f")"
  done
fi
exit "$status"
WRAP
chmod +x "$dir/lilypond"
