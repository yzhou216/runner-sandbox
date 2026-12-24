#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# Usage: commits.sh REPO PIECE OUT COMMIT...
# For each commit, puts ftp/PIECE as it is at the commit into REPO (the rest
# stays at the head), engraves it with build.sh into OUT/COMMIT, and runs
# nix fmt on the piece, recording in OUT/COMMIT/fmt.txt what it changes.
set -o errexit -o nounset -o pipefail
repo=$1 piece=$2 out=$3
shift 3
mkdir --parents "$out"
out=$(cd "$out" && pwd)
for c in "$@"; do
  git -C "$repo" reset --quiet --hard HEAD
  git -C "$repo" clean --quiet --force -d -x -- "ftp/$piece"
  rm --recursive --force -- "${repo:?}/ftp/${piece:?}"
  git -C "$repo" checkout --quiet "$c" -- "ftp/$piece"
  git -C "$repo" ls-files -- "ftp/$piece" | wc --lines >"$out.$c.count" || true
  mkdir --parents "$out/$c"
  mv "$out.$c.count" "$out/$c/files-count.txt"
  [[ -n ${FMT_ONLY:-} ]] || bash "$(dirname "$0")/build.sh" "$repo" "$piece" "$out/$c"
  (cd "$repo" && git add --all -- "ftp/$piece" && nix fmt -- "ftp/$piece" >"$out/$c/fmt-run.txt" 2>&1 || true)
  git -C "$repo" diff --stat -- "ftp/$piece" >"$out/$c/fmt.txt"
  git -C "$repo" diff -- "ftp/$piece" >"$out/$c/fmt.diff"
done
git -C "$repo" reset --quiet --hard HEAD
