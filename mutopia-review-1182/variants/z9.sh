#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# z9: Sym9 without page-limit-inter-system-space = ##t in the paper blocks of the four scores
set -o errexit -o nounset -o pipefail
for f in ftp/DvorakA/O95/Sym9/Sym9-lys/Mvt{1_Adagio,2_Largo,3_Scherzo,4_conFuoco}.ly; do
  test "$(grep -c "^  page-limit-inter-system-space = ##t$" "$f")" = 1
  sed -i "/^  page-limit-inter-system-space = ##t$/d" "$f"
  diff -u -- "$SESSION/$f" "$f" || true
done
! grep -rn page-limit-inter-system-space ftp/DvorakA/O95/Sym9
