#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
set -euo pipefail
cd ftp/VivaldiA/O8/winter/winter-lys
# Remove the layout code of the sonnet voices
sed --in-place --expression='/outside-staff-priority/d' --expression='/^ *\\noBreak$/d' --expression="s/\\\\translate #'(1 \\. 0) //" winter-sonnet.ly
