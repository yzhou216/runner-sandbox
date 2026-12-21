#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: variant.sh VARIANT
#
# Changes the checkout of the pull request in the current directory into
# the variant VARIANT: head leaves it as it is; a4i-nb17 deletes the
# \break before bar 17 and a4i-nd45 the call #(Dynamik 0 2.4 #t) before
# the p of bar 45 of a4-PS-chopin-25-02-i.ly; wfi-19 restores the
# #(set-global-staff-size 19) of chopin-op-10-09-wfi.ly that bf80a1fa9
# removes.  Fails if the line is not the expected one.
set -o errexit -o nounset -o pipefail

file=ftp/ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys/a4-PS-chopin-25-02-i.ly

delete_line() {
  local line=$1 expected=$2
  if [[ $(sed --quiet "${line}p" "$file") != "$expected" ]]; then
    printf 'line %s of %s is not %s\n' "$line" "$file" "$expected" >&2
    exit 1
  fi
  sed --in-place "${line}d" "$file"
}

case $1 in
head) ;;
a4i-nb17) delete_line 1928 '    \break' ;;
a4i-nd45) delete_line 1976 '    #(Dynamik 0 2.4 #t)' ;;
wfi-19)
  wfi=ftp/ChopinFF/O10/chopin-op-10-09-wfi/chopin-op-10-09-wfi.ly
  if [[ $(sed --quiet 30p "$wfi") != '\include "deutsch.ly"' ]]; then
    printf 'line 30 of %s is not the include\n' "$wfi" >&2
    exit 1
  fi
  sed --in-place '30a #(set-global-staff-size 19)' "$wfi"
  ;;
*)
  printf 'unknown variant %s\n' "$1" >&2
  exit 1
  ;;
esac
git diff --stat
