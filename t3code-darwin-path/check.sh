#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Switches to the configuration of the flake that FLAKE names, then starts
# login shells with the environment of the T3 Code server, as its terminals
# and its sign-in for Claude start the shell of the user on Darwin, and
# checks whether they find claude.  EXPECT is "found" or "missing".
set -euo pipefail
flake=${FLAKE:?}
expect=${EXPECT:?}
state=${RUNNER_TEMP:?}
label=org.nixos.t3code
domain=gui/$(id -u)
mkdir -p out

# programs.bash of nix-darwin replaces the installer's /etc/bashrc
if [[ -e /etc/bashrc && ! -e /etc/bashrc.before-nix-darwin ]]; then
  sudo mv /etc/bashrc /etc/bashrc.before-nix-darwin
fi

nix build -L "$flake#darwinConfigurations.t3code.system" -o "$state/system" 2>&1 |
  tee out/build.log | tail -n 20
sudo "$state/system/sw/bin/darwin-rebuild" switch --flake "$flake#t3code" 2>&1 |
  tee out/switch.log
test "$(readlink -f /run/current-system)" = "$(readlink -f "$state/system")"
# shellcheck disable=SC2012
ls -l /run/current-system/sw/bin/ | tee out/sw-bin.txt
cp /etc/bashrc out/etc-bashrc.txt

pid=
for _ in $(seq 90); do
  pid=$(launchctl print "$domain/$label" 2>/dev/null | awk '$1 == "pid" { print $3 }')
  [[ -n $pid ]] && break
  sleep 2
done
test -n "$pid"
ps -o command= -p "$pid" | tee out/process.txt
server_path=$(ps -E -ww -o command= -p "$pid" | tr ' ' '\n' | sed -n 's/^PATH=//p' | head -n 1)
echo "$server_path" | tee out/server-path.txt
# The server itself has claude, from the wrapper of the package
grep -q -- '-claude-code-' out/server-path.txt

: >out/login-shell.txt
for shell in /bin/bash /run/current-system/sw/bin/bash; do
  [[ -x $shell ]] || continue
  echo "== $shell" >>out/login-shell.txt
  # shellcheck disable=SC2016
  env -i HOME="$HOME" USER="$USER" LOGNAME="$USER" TERM=xterm-256color \
    SHELL="$shell" PATH="$server_path" \
    "$shell" -l -i -c 'echo "PATH=$PATH"; echo "claude=$(command -v claude || echo missing)"' \
    </dev/null >>out/login-shell.txt 2>&1
done
cat out/login-shell.txt

case $expect in
found)
  readlink -f /run/current-system/sw/bin/claude | tee out/claude.txt
  grep -q -- '-claude-code-.*/bin/claude$' out/claude.txt
  /run/current-system/sw/bin/claude --version | tee out/claude-version.txt
  test "$(grep -c '^claude=/run/current-system/sw/bin/claude$' out/login-shell.txt)" -ge 1
  if grep -q '^claude=missing$' out/login-shell.txt; then exit 1; fi
  ;;
missing)
  test ! -e /run/current-system/sw/bin/claude
  test "$(grep -c '^claude=missing$' out/login-shell.txt)" -ge 1
  if grep -q '^claude=/' out/login-shell.txt; then exit 1; fi
  ;;
esac
