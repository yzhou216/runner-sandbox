#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: prep.sh KIND
#
# Run at the root of a clone of the project.  Applies, in the old syntax,
# the hand edits that the update commit of the piece lists, so that the
# build converts the piece with convert-ly as the update does.
set -o errexit -o nounset -o pipefail
case $1 in
  rialto)
    m=ftp/GershwinG/rialto_ripples/rialto_ripples-lys/rialto_ripples-music.ly
    sed --in-place -e "1{/old-relative/d}" -e 's/^    d4 \\grace {$/    d,4 \\grace {/' "$m"
    ;;
  autumn)
    d=ftp/VivaldiA/O8/autumn/autumn-lys
    sed --in-place -e "1{/old-relative/d}" "$d/autumn1.ly" "$d/autumn3.ly"
    sed --in-place -e "s/^        f8_ \\\\markup{\"Piano\"} c c c/        f'8_ \\\\markup{\"Piano\"} c c c/" \
      -e "s/^    a'8 a a bes /    a8 a a bes /" "$d/autumn1.ly"
    ;;
  "") ;;
  *) exit 2 ;;
esac
git diff --stat
