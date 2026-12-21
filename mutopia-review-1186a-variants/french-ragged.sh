#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Deletes ragged-bottom and ragged-last-bottom from the paper block of
# french-suite-3.ly.
set -o errexit -o nounset -o pipefail
piece=BachJS/BWV814/french-suite-3
f=ftp/$piece/french-suite-3-lys/french-suite-3.ly
sed --in-place --regexp-extended '/^  ragged-(last-)?bottom = ##t$/d' "$f"
git diff -- "$f"
printf '%s\n' "$piece" >../pieces.txt
