#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the time zone probe of django/probe.nix in each variant and prints
# what each saw.  A variant that Nix refuses is reported, not fatal.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p nixpkgs results
curl -sSfL "https://github.com/NixOS/nixpkgs/archive/$REV.tar.gz" |
  tar -xz --strip-components=1 -C nixpkgs
nix config show sandbox
ls -ld /usr/share/zoneinfo /etc/localtime /var/db/timezone
for v in plain varDb varDbProp; do
  echo "=== variant $v"
  nix-build --no-out-link --arg variant "\"$v\"" "$here/probe.nix" 2>&1 | tee "results/probe-$v.log"
  echo "exit ${PIPESTATUS[0]}"
done
