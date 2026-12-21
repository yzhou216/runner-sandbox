#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Moves the music of each KV525 part into an .ily file that the part and
# the score include, in the 2.26 source of the merge, so that the build of
# master takes each part as a score of its own; drops iftop, ifntop,
# istop, and the \bookOutputName of each part, which then have no use.
set -o errexit -o nounset -o pipefail
piece=MozartWA/KV525/eine-kleine-nachtmusik-mvt1
python3 -I "${0%/*}/kv525-ily.py" "ftp/$piece/eine-kleine-nachtmusik-mvt1-lys"
git add --all -- "ftp/$piece"
git diff --cached --stat -- "ftp/$piece"
git diff --cached -- "ftp/$piece" | grep -v -E '^[-+ ]    ' || true
printf '%s\n' "$piece" >../pieces.txt
