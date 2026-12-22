#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: tree.sh TREE
#
# Checks out TREE in the clone of the project in the current directory:
# head is the head of pull request 1189 (treewide/guile) with its own
# build; base is the branch below it, treewide/sceaux-2.26, the state
# before the pull request.
set -o errexit -o nounset -o pipefail
case $1 in
head) rev=4416236bd272284c7a479f1acbbb63bcd446664a ;;
base) rev=33c6405562fd0cabc2fef30f18bb604132f30a97 ;;
*)
  printf 'unknown tree %s\n' "$1" >&2
  exit 1
  ;;
esac
git fetch --quiet --depth=1 origin "$rev"
git checkout --quiet --detach "$rev"
git log -1 --format='checkout %H %s'
