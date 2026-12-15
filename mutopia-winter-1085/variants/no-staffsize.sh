#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
set -euo pipefail
cd ftp/VivaldiA/O8/winter/winter-lys
# Remove the global staff size of the score
sed --in-place '/set-global-staff-size/d' winter-score.ly
