#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds t3code of the nixpkgs tree at $1 (owner/repo/rev on GitHub), with
# Claude Code enabled as the flake of yzhou216 builds it, and starts its
# server to check that it serves the web GUI.
set -euo pipefail

src=$1
out=${OUT:-out}
mkdir -p "$out"

tarball="https://github.com/${src%/*}/archive/${src##*/}.tar.gz"
expr="
  let pkgs = import (fetchTarball \"$tarball\") {
    config.allowUnfreePredicate = p: (p.pname or \"\") == \"claude-code\";
  };
  in pkgs.t3code.override { enableClaude = true; }
"

status=0
nix build -L --impure --keep-going --print-out-paths --out-link result \
  --expr "$expr" 2>&1 | tee "$out/build.log" || status=$?
if [ "$status" != 0 ]; then
  echo "build failed with $status" | tee -a "$out/summary"
  exit "$status"
fi
echo "build succeeded: $(readlink result)" | tee -a "$out/summary"

ls -la result/bin result/Applications 2>&1 | tee "$out/layout.txt"
result/bin/t3 --version 2>&1 | tee "$out/version.txt"

# Claude Code on the PATH of the wrapped server
grep -a -o '[^:"]*claude-code[^:/"]*' result/bin/t3 | sort -u | tee "$out/claude.txt"
test -s "$out/claude.txt"

result/bin/t3 serve --host 127.0.0.1 --port 3773 >"$out/serve.log" 2>&1 &
pid=$!
ready=
for _ in $(seq 1 90); do
  if curl --fail -s --max-time 5 http://127.0.0.1:3773/ >"$out/index.html"; then
    ready=yes
    break
  fi
  kill -0 "$pid" 2>/dev/null || break
  sleep 2
done
kill "$pid" 2>/dev/null || true
wait "$pid" 2>/dev/null || true
if [ -z "$ready" ] || ! grep -qi '<html' "$out/index.html"; then
  echo "server did not serve the web GUI" | tee -a "$out/summary"
  tail -50 "$out/serve.log"
  exit 1
fi
echo "server served the web GUI" | tee -a "$out/summary"
grep -i 'claude' "$out/serve.log" | tee "$out/claude-health.txt" || true
