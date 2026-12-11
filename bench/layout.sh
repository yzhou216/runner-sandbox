#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Unpack the build-*.tar artifacts of build.sh into www/<build>/, each with
# the patched index.html, and gather their timings and sizes into results/.

set -euxo pipefail
shopt -s nullglob

for tar in build-*.tar; do
  tar -xf "$tar"
done
mkdir -p www results
for site in out/*/sites/*; do
  name=$(basename "$site")
  cp -r "$site" "www/$name"
  cp milestone-2/site/index.html "www/$name/"
done
ls -la www/* out/*/bin
cat out/*/builds.jsonl out/*/sizes.jsonl > results/builds.jsonl
