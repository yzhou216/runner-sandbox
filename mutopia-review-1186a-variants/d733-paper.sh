#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Deletes line-width and the left-margin that the three D733 marches
# compute from it, which leaves the margins to the defaults of 2.26.
set -o errexit -o nounset -o pipefail
pieces=()
for n in 1 2 3; do
  p=SchubertF/D733/SchubertF-D733-$n-TroisMarches
  sed --in-place --regexp-extended \
    -e '/^  line-width = 186\\mm$/d' \
    -e '/^  #\(define left-margin \(\/ \(- paper-width  \(\* 186 mm\)\) 2\)\)$/d' \
    "ftp/$p/SchubertF-D733-$n-TroisMarches.ly"
  pieces+=("$p")
done
git diff
[[ $(git diff --numstat | awk '{ s += $2 } END { print s }') == 6 ]]
printf '%s\n' "${pieces[@]}" >../pieces.txt
