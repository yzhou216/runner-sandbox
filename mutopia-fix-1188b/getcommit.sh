#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: getcommit.sh COMMIT (in a clone of the project)
#
# Makes COMMIT available: from the project if it has it, otherwise from
# series.bundle, the unpushed commits on base.txt.  Fetches with depth 1
# only in a shallow clone.
set -o errexit -o nounset -o pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
commit=$1
depth=()
[[ $(git rev-parse --is-shallow-repository) == true ]] && depth=(--depth=1)
git fetch --quiet "${depth[@]}" origin "$commit" 2>/dev/null && exit 0
git fetch --quiet "${depth[@]}" origin "$(cat "$here/base.txt")"
git fetch --quiet "$here/series.bundle" '+refs/heads/*:refs/remotes/bundle/*'
git cat-file -e "$commit^{commit}"
