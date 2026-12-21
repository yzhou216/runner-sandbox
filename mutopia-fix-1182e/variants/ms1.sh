#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# ms1: minuit_chretiens without the \slurUp of the slur of the triplet of
# the lower staff in bar 27 at line 282
set -o errexit -o nounset -o pipefail
# shellcheck source=lib.sh
. "$SESSION/variants/lib.sh"
f=ftp/AdamA/minuit_chretiens/minuit_chretiens.ly
edit "$f" 282 's/\\once \\override NoteHead #\x27transparent = ##t \\slurUp mi8 \(\[/\\once \\override NoteHead #\x27transparent = ##t mi8 ([/'
check "$f" 2
