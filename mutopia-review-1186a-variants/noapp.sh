#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Turns off every extra-offset override and tweak of Archangelsky and
# Ippolitov-Ivanov, and the \hspace #-3 of the two Archangelsky texts,
# by renaming the property, which 2.26 then ignores with a warning.
set -o errexit -o nounset -o pipefail
pieces=(ArchangelskyA/archangelsky-let-us-hasten Ippolitov-IvanovM/O37/ippolitov-ivanov-liturgy)
for p in "${pieces[@]}"; do
  grep --recursive --files-with-matches --null extra-offset "ftp/$p" |
    xargs --null --no-run-if-empty sed --in-place 's/extra-offset/no-extra-offset/g'
done
sed --in-place 's/\\hspace #-3 //' ftp/ArchangelskyA/archangelsky-let-us-hasten/archangelsky-let-us-hasten.ly
git diff --stat
printf '%s\n' "${pieces[@]}" >../pieces.txt
