#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Helpers shared by the checks of the upstream patch series.

# Clones URL at REV into DIR, applies the patches of PATCHDIR with git am
# when VARIANT is "patched", and prints the head.
clone_at() {
  local url=$1 rev=$2 dir=$3 patchdir=${4:-}
  git clone --quiet "$url" "$dir"
  git -C "$dir" checkout --quiet "$rev"
  if [ "${VARIANT:-}" = patched ] && [ -n "$patchdir" ]; then
    git -C "$dir" -c user.name=ci -c user.email=ci@example.invalid am --quiet "$patchdir"/0*.patch
  fi
  git -C "$dir" log --oneline -n 12
}
