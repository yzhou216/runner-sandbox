#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Leaves the tree of the merge as it is.
set -o errexit -o nounset -o pipefail
printf '%s\n' ArchangelskyA/archangelsky-let-us-hasten BachJS/BWV814/french-suite-3 \
  Ippolitov-IvanovM/O37/ippolitov-ivanov-liturgy MozartWA/KV525/eine-kleine-nachtmusik-mvt1 \
  SchubertF/D717/SchubertF-D717-Suleika-2 SchubertF/D733/SchubertF-D733-1-TroisMarches \
  SchubertF/D733/SchubertF-D733-2-TroisMarches SchubertF/D733/SchubertF-D733-3-TroisMarches >../pieces.txt
