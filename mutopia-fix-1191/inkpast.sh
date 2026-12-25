#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: inkpast.sh NAME
#
# Downloads the colored PDFs of the job NAME of the run that rescan-run.txt
# names (artifact pdf-NAME) and lists with inkpast.py the ink of each grob
# that ends past the right end of the staves.  Writes inkpast.txt in the
# current directory.
set -o errexit -o nounset -o pipefail
name=$1
here=$(cd "$(dirname "$0")" && pwd)
run=$(grep -v '^#' "$here/rescan-run.txt" | head -n 1)
top=$PWD
mkdir ip
cd ip
gh run download "$run" --repo "$GITHUB_REPOSITORY" --name "pdf-$name" --dir dl
tar --extract --file=dl/pdfs.tar
printf 'inkpast of pdf-%s of run %s\n' "$name" "$run" >"$top/inkpast.txt"
PY='(builtins.getFlake "github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18").legacyPackages.x86_64-linux.python3.withPackages (p: [p.pymupdf p.shapely p.numpy p.fonttools])'
# shellcheck disable=SC2016
HERE=$here nix shell --impure --expr "$PY" --command bash -c '
  set -o errexit -o nounset -o pipefail
  find colored -mindepth 3 -maxdepth 3 -type d -print0 | sort --zero-terminated |
    xargs --null --no-run-if-empty python3 -I "$HERE/inkpast.py"' >>"$top/inkpast.txt" 2>&1
