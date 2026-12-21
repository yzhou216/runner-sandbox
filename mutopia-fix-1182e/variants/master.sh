#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
#
# master: the files of the pieces on master at TOOLING in place of the
# snapshot, without their dangling symbolic links
set -o errexit -o nounset -o pipefail
mapfile -t pieces <"$LIST"
for p in "${pieces[@]}"; do
  [ -n "$p" ] || continue
  rm -rf -- "ftp/$p"
  git checkout HEAD -- "ftp/$p"
  find "ftp/$p" -xtype l -print -delete
done
git status --short -- ftp
