#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: rescan.sh NAME
#
# Downloads the colored PDFs of the job NAME of the run that rescan-run.txt
# names (artifact pdf-NAME), scans them again with scan.py, and sorts the
# contacts with classify.py.  Writes rescan.tgz in the current directory.
# The plain PDFs are not in the artifact, so the layout rows of the new
# scan say missing; the layout check of the earlier run stands.
set -o errexit -o nounset -o pipefail
name=$1
here=$(cd "$(dirname "$0")" && pwd)
run=$(grep -v '^#' "$here/rescan-run.txt" | head -n 1)
top=$PWD
mkdir rs
cd rs
gh run download "$run" --repo "$GITHUB_REPOSITORY" --name "pdf-$name" --dir dl
tar --extract --file=dl/pdfs.tar
mkdir scan evidence
printf 'rescan of pdf-%s of run %s\n' "$name" "$run" >evidence/scan.log
PY='(builtins.getFlake "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf p.shapely p.numpy p.fonttools])'
# shellcheck disable=SC2016
HERE=$here nix shell --impure --expr "$PY" --command bash -c '
  set -o errexit -o nounset -o pipefail
  start=$SECONDS
  i=0
  find colored -mindepth 3 -maxdepth 3 -type d | sort | while IFS= read -r d; do
    i=$((i + 1)); printf "%s\0%s\0" "scan/$i.tsv" "$d"
  done | xargs --null --no-run-if-empty --max-args=2 --max-procs="$(nproc)" python3 -I "$HERE/scan.py"
  printf "scan took %s s\n" "$((SECONDS - start))"
  python3 -I "$HERE/classify.py" evidence/classified scan/*.tsv' 2>&1 | tee --append evidence/scan.log
tar --create --gzip --file="$top/rescan.tgz" evidence scan
