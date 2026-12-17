#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: collect.sh SHARD OUT PIECES
#
# Run at the root of a MutopiaProject checkout after make pieces, with
# qpdf and unzip on the path.  Writes OUT, a tar file with the checksum
# of every file under dist/ftp, the pages of every PDF, the logs and
# metadata of the pieces, and dist/ftp of each piece whose log has a
# compressed page or a score engraved again or that the file PIECES
# lists, which compare.sh reads.

set -o errexit -o nounset -o pipefail
export LC_ALL=C

shard=$1
out=$2
pieces=$3
mkdir -p results

# Checksum of every published file, by its path under dist/ftp
(cd dist/ftp && find . -type f -print0 | sort --zero-terminated |
  xargs --null --no-run-if-empty sha256sum) >"results/sums-$shard.txt"

# Pages of every PDF, by its path under dist/ftp, and of every PDF in a
# zip file, by the path of the zip file and the name of the PDF
(
  cd dist/ftp
  tmp=$(mktemp --directory)
  find . -type f \( -name '*.pdf' -o -name '*-pdfs.zip' \) | sed 's#^\./##' | sort |
    while IFS= read -r file; do
      case $file in
        *.pdf) printf '%s\t%s\n' "$file" "$(qpdf --show-npages "$file")" ;;
        *.zip)
          rm --recursive --force -- "${tmp:?}"/*
          unzip -q "$file" -d "$tmp"
          find "$tmp" -name '*.pdf' | sort | while IFS= read -r pdf; do
            printf '%s:%s\t%s\n' "$file" "${pdf#"$tmp"/}" "$(qpdf --show-npages "$pdf")"
          done
          ;;
      esac
    done
  rm --recursive --force -- "$tmp"
) >"results/pages-$shard.txt"

# Pieces whose PDFs to keep
{
  grep --recursive --files-with-matches --extended-regexp \
    'has been compressed|engraved again with page-breaking' build/logs |
    sed 's#^build/logs/##; s#\.log$##' || true
  grep --invert-match '^#' "$pieces"
} | sort --unique >"results/kept-$shard.txt"

{
  printf '%s\n' results build/logs build/meta
  sed 's#^#dist/ftp/#' "results/kept-$shard.txt" | while IFS= read -r dir; do
    [[ ! -d $dir ]] || printf '%s\n' "$dir"
  done
} >results/files.txt
tar --create --file="$out" --files-from=results/files.txt
