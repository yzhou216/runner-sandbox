#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: gaps.sh RUN.NAME
#
# Downloads the colored PDFs of the job NAME of the run RUN (artifact
# pdf-NAME) and measures the compressed pages of each with staffgaps.py.
# Writes gaps.txt in the current directory.
set -o errexit -o nounset -o pipefail
entry=$1
run=${entry%%.*}
name=${entry#*.}
[[ -n $run && -n $name && $run != "$entry" ]] || exit 2
here=$(cd "$(dirname "$0")" && pwd)
top=$PWD
mkdir gp
cd gp
gh run download "$run" --repo "$GITHUB_REPOSITORY" --name "pdf-$name" --dir dl
tar --extract --file=dl/pdfs.tar
printf 'staffgaps of pdf-%s of run %s\n' "$name" "$run" >"$top/gaps.txt"
PY='(builtins.getFlake "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf p.shapely p.numpy p.fonttools])'
HERE=$here nix shell --impure --expr "$PY" --command bash -c 'python3 -I "$HERE/staffgaps.py" colored' >>"$top/gaps.txt" 2>&1
