#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: verify/run.sh base|fixed
#
# Re-fetches the socalabs-sid source and builds the docuseal web assets at the
# base revision or at the head of yzhou216/nixpkgs structured-attrs-more, and
# writes the evidence to evidence.txt.
set -uo pipefail
case $1 in
base) repo=https://github.com/NixOS/nixpkgs rev=6323e7ef1749e28662043132d16d0c6504d69801 ;;
fixed) repo=https://github.com/yzhou216/nixpkgs rev=07401dc24e36c209f20799bc8c4bcf0b5e188a59 ;;
esac
git init -q np && git -C np fetch -q --depth 1 "$repo" "$rev" && git -C np checkout -q FETCH_HEAD
mkdir -p logs

nix-build np -A socalabs-sid.src --no-out-link >/dev/null 2>logs/sid-substitute.log
if nix-build np -A socalabs-sid.src --check --no-out-link >/dev/null 2>logs/sid-check.log; then
  echo "$1 socalabs-sid.src: re-fetch OK, same hash"
else
  echo "$1 socalabs-sid.src: re-fetch FAILED"
  grep -m3 -iE 'permission denied|host key|could not read|fatal' logs/sid-check.log | sed 's/^/  /'
fi

if out=$(nix-build np -A docuseal.docusealWeb --no-out-link 2>logs/docuseal.log); then
  echo "$1 docuseal.docusealWeb: OK $out"
  echo "  files: $(find "$out" -type f | wc -l), size: $(du -sh "$out" | cut -f1)"
  echo "  JS files with a content hash in the name: $(find "$out" -name '*.js' | grep -cE -- '-[0-9a-f]{16,}\.js$')"
  echo "  JS files without: $(find "$out" -name '*.js' | grep -cvE -- '-[0-9a-f]{16,}\.js$')"
  find "$out" -name '*.js' | head -4 | sed "s|$out|  \$out|"
  grep -m3 -iE 'production|development' logs/docuseal.log | sed 's/^/  log: /'
else
  echo "$1 docuseal.docusealWeb: FAILED"
  tail -5 logs/docuseal.log | sed 's/^/  /'
fi
