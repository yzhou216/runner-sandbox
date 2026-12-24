#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: stubs.sh DIR
#
# Writes DIR/lilypond and DIR/convert-ly, which do nothing and succeed, and
# DIR/lilypond prints the version 2.26.0, so that engrave-piece.sh runs
# its checks on every piece quickly and fails each that passes them with
# "LilyPond wrote no PDF".
set -o errexit -o nounset -o pipefail
dir=$1
mkdir -p -- "$dir"
printf '#!/usr/bin/env bash\n[[ ${1:-} != --version ]] || printf "GNU LilyPond 2.26.0\\n"\nexit 0\n' >"$dir/lilypond"
printf '#!/usr/bin/env bash\nexit 0\n' >"$dir/convert-ly"
chmod +x -- "$dir/lilypond" "$dir/convert-ly"
