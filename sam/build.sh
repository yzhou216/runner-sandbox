#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Usage: sam/build.sh <before|after> <attr>...
# Builds each attribute of sam/pkgs.nix from the base or the head revision and
# prints the evidence lines for it.  Exits 1 if any build fails.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/revs.sh"
side=$1
shift
mkdir -p results
status=0
for attr in "$@"; do
  case $side:$attr in
    before:*) url=https://github.com/NixOS/nixpkgs/archive/$BASE.tar.gz ;;
    after:ghui | after:css-variables-language-server) url=https://github.com/yzhou216/nixpkgs/archive/$HEAD_NPM.tar.gz ;;
    after:tcl-expect) url=https://github.com/yzhou216/nixpkgs/archive/$HEAD_TCL.tar.gz ;;
    after:*) url=https://github.com/yzhou216/nixpkgs/archive/$HEAD.tar.gz ;;
  esac
  src="builtins.fetchTarball \"$url\""
  log=results/$side-$attr.log
  if out=$(nix-build --no-out-link --keep-going --cores 0 -A "$attr" "$here/pkgs.nix" \
      --arg nixpkgs "$src" 2> >(tee "$log" >&2)); then
    echo "BUILD $side $attr OK $out"
  else
    echo "BUILD $side $attr FAILED"
    status=1
    continue
  fi
  case $attr in
    yt-dlp)
      echo "EVIDENCE $side $attr: wrapper PATH entries with a double quote:"
      grep -n '^PATH=' "$out/bin/yt-dlp" | grep '"' || echo "  none" ;;
    ghui | css-variables-language-server)
      echo "EVIDENCE $side $attr: npm calls:"
      sed 's/^/  /' "$out/nix-support/npm-args" ;;
    octave-statistics)
      echo "EVIDENCE $side $attr: required-octave-packages:"
      sed 's/^/  /' "$out/nix-support/required-octave-packages" ;;
    k3s-bundle)
      echo "EVIDENCE $side $attr: go env CGO_CFLAGS:"
      grep -h "GO-CGO_CFLAGS" "$log" | sed "s/^/  /" ;;
  esac
done
exit $status
