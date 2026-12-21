#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Puts back the 2.10 source of KV525 from before the pull request and moves
# the music of each part into an .ily file that the part and the score
# include, so that the build of master takes each part as a score of its
# own; drops iftop, ifntop, and istop, which then have no use, and converts
# nothing by hand.
set -o errexit -o nounset -o pipefail
piece=MozartWA/KV525/eine-kleine-nachtmusik-mvt1
git checkout 386c76044771c5c8642d664cef945aeff55a1fb1 -- "ftp/$piece"
python3 -I "${0%/*}/kv525-ily.py" "ftp/$piece/eine-kleine-nachtmusik-mvt1-lys"
git add --all -- "ftp/$piece"
git diff --cached --stat 386c76044771c5c8642d664cef945aeff55a1fb1 -- "ftp/$piece"
git diff --cached 386c76044771c5c8642d664cef945aeff55a1fb1 -- "ftp/$piece" | grep -v -E '^[-+ ]    ' || true
printf '%s\n' "$piece" >../pieces.txt
