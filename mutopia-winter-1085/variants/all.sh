#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
set -euo pipefail
cd ftp/VivaldiA/O8/winter/winter-lys
# Remove all layout code: paper, staff size, sonnet, line breaks, spacing
sed --in-place --expression='/^\\paper {$/,/^}$/d' --expression='/set-global-staff-size/d' winter-score.ly
sed --in-place --expression='/outside-staff-priority/d' --expression='/^ *\\noBreak$/d' --expression="s/\\\\translate #'(1 \\. 0) //" winter-sonnet.ly
sed --in-place --expression='/^ *\\noBreak$/d' --expression='/keep-inside-line/d' --expression='/common-shortest-duration/d' winter1.ly winter1a.ly winter-score.ly winter-solo.ly
