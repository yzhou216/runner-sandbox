#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: checkout.sh TREE
#
# Checks out MutopiaProject at MUTOPIA_SHA into mutopia/ and applies the
# patches of TREE, as the workflow describes.

set -o errexit -o nounset -o pipefail

dir=$(dirname -- "${BASH_SOURCE[0]}")
case $1 in
  old) patches=() ;;
  new) patches=(0001) ;;
  dev) patches=(0002) ;;
  mr) patches=(0002 0003) ;;
  mr-new) patches=(0001 0002 0003) ;;
  *)
    printf 'unknown tree: %s\n' "$1" >&2
    exit 1
    ;;
esac

git init --quiet mutopia
git -C mutopia fetch --quiet --depth 1 https://github.com/MutopiaProject/MutopiaProject "$MUTOPIA_SHA"
git -C mutopia checkout --quiet FETCH_HEAD
for patch in "${patches[@]}"; do
  git -C mutopia apply --verbose "$PWD/$dir/$patch"-*.patch
done
git -C mutopia status --short
