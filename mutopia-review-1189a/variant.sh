#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: variant.sh VARIANT
#
# Checks out the tree of VARIANT in the clone of the project in the
# current directory and applies its change:
#   staffsize  head of pull request 1189, with
#              #(set-global-staff-size layoutStaffSize) after each
#              layoutStaffSize definition of the bwv0036b entry files,
#              where the update removed #(set-global-staff-size
#              #'layoutStaffSize)
#   head       head of pull request 1189, unchanged
#   pre-fix    8a7aff6cc, the lwv71 update before 4416236bd
set -o errexit -o nounset -o pipefail
case $1 in
staffsize | head) rev=4416236bd272284c7a479f1acbbb63bcd446664a ;;
pre-fix) rev=8a7aff6ccf561fbd4766474f89813884fe78e41e ;;
*)
  printf 'unknown variant %s\n' "$1" >&2
  exit 1
  ;;
esac
git fetch --quiet --depth=1 origin "$rev"
git checkout --quiet --detach "$rev"
git log -1 --format='checkout %H %s'
if [[ $1 == staffsize ]]; then
  dir=ftp/BachJS/BWV36b/bwv0036b/bwv0036b-lys
  for f in "$dir"/bwv0036b_*.ly; do
    if grep --quiet '^layoutStaffSize = #' "$f" && ! grep --quiet 'set-global-staff-size' "$f"; then
      sed --in-place '/^layoutStaffSize = #/a #(set-global-staff-size layoutStaffSize)' "$f"
      printf 'patched %s\n' "$f"
    fi
  done
  git diff --stat
fi
