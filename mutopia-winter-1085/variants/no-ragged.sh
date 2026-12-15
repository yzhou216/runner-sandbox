#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
set -euo pipefail
cd ftp/VivaldiA/O8/winter/winter-lys
# Remove the \paper block with ragged-bottom
sed --in-place '/^\\paper {$/,/^}$/d' winter-score.ly
