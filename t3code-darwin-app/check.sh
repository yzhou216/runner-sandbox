#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds t3code of the nixpkgs tree at $1 (owner/repo/rev on GitHub) as the
# flake of yzhou216 builds it for galapagos, installs its app bundle the way
# nix-darwin does (buildEnv of /Applications, then rsync into Nix Apps),
# opens the app, and checks that the running app has Claude Code on its
# PATH.  The unwrapped app bundle serves as a control that must lack it.
set -euo pipefail

src=$1
out=${OUT:-out}
mkdir -p "$out"
summary=$out/summary
fail=0

tarball="https://github.com/${src%/*}/archive/${src##*/}.tar.gz"
expr="
  let
    pkgs = import (fetchTarball \"$tarball\") {
      config.allowUnfreePredicate = p: (p.pname or \"\") == \"claude-code\";
    };
    t3code = pkgs.t3code.override {
      enableClaude = true;
      enableOpencode = true;
    };
  in
  {
    wrapped = pkgs.buildEnv {
      name = \"system-applications\";
      paths = [ t3code ];
      pathsToLink = [ \"/Applications\" ];
    };
    unwrapped = pkgs.buildEnv {
      name = \"system-applications-unwrapped\";
      paths = [ t3code.unwrapped ];
      pathsToLink = [ \"/Applications\" ];
    };
    inherit (pkgs) rsync;
  }
"

for attr in wrapped unwrapped rsync; do
  nix build -L --impure --out-link "result-$attr" --expr "($expr).$attr" 2>&1 |
    tee -a "$out/build.log"
done

app='T3 Code (Beta).app'

# Same rsync flags as modules/system/applications.nix of nix-darwin
install_apps() {
  local from=$1 to=$2
  mkdir -p "$to"
  result-rsync/bin/rsync --checksum --copy-unsafe-links --archive --delete \
    --chmod=-w --no-group --no-owner "$from/Applications/" "$to"
}

check() {
  local name=$1 env=$2 want=$3
  local dir=$HOME/Applications/$name
  install_apps "$env" "$dir"
  {
    echo "== $name: bundle layout"
    ls -laR "$dir/$app/Contents/MacOS"
    file "$dir/$app/Contents/MacOS/"*
  } 2>&1 | tee "$out/$name-layout.txt"
  grep -a -o '/nix/store/[a-z0-9]*-claude-code[^/:"]*' \
    "$dir/$app/Contents/MacOS/T3 Code (Beta)" | sort -u >"$out/$name-exe-claude.txt" || true

  open -n "$dir/$app"
  local pids=
  for _ in $(seq 1 60); do
    pids=$(pgrep -f 't3code/apps/desktop' || true)
    [ -n "$pids" ] && break
    sleep 2
  done
  sleep 20
  screencapture -x "$out/$name.png" || true
  pgrep -fl 't3code' >"$out/$name-processes.txt" 2>&1 || true
  : >"$out/$name-path.txt"
  for pid in $(pgrep -f 't3code' || true); do
    {
      echo "== pid $pid: $(ps -o command= -p "$pid" | cut -c1-200)"
      ps -wwE -o command= -p "$pid" | tr ' ' '\n' | grep '^PATH=' || echo "(no PATH)"
    } >>"$out/$name-path.txt" 2>&1
  done
  cat "$out/$name-path.txt"

  if [ -z "$pids" ]; then
    echo "$name: the app did not start" | tee -a "$summary"
    fail=1
  elif grep '^PATH=' "$out/$name-path.txt" | grep -q 'claude-code'; then
    echo "$name: running app has Claude Code on its PATH" | tee -a "$summary"
    [ "$want" = yes ] || fail=1
  else
    echo "$name: running app lacks Claude Code on its PATH" | tee -a "$summary"
    [ "$want" = no ] || fail=1
  fi

  pkill -f 't3code' || true
  sleep 5
}

check "Nix Apps" result-wrapped yes
check "Nix Apps unwrapped" result-unwrapped no
exit "$fail"
