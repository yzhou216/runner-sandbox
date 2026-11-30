#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Reduction of the disko-install failure.  Makes a fresh git flake in
# DIR, asks the nix in NIXBIN for its metadata as disko-install does,
# checks whether the reported path exists, and hands it to getFlake in
# a second process, as disko-install does with nix-build.  With OWNER
# set, the flake belongs to that user, as a clone of the nixos user
# would.
#
# Usage: flake-metadata.sh LABEL NIXBIN DIR

set -u

label=$1
nixbin=$2
dir=$3
x=(--extra-experimental-features 'nix-command flakes')

echo "== $label: $("$nixbin"/nix --version)"
mkdir -p "$dir"
git -C "$dir" init -q
printf '{ outputs = _: { answer = "%s"; }; }\n' "$label-$(date +%s%N)" >"$dir/flake.nix"
git -C "$dir" add flake.nix
git -C "$dir" -c user.name=probe -c user.email=probe@localhost commit -qm probe
if [ -n "${OWNER-}" ]; then
  chown -R "$OWNER" "$dir"
fi

if ! json=$("$nixbin"/nix "${x[@]}" flake metadata --json "$dir"); then
  echo "$label: flake metadata failed"
  exit 1
fi
path=$(jq -r .path <<<"$json")
echo "$label: path=$path"
if [ -e "$path" ]; then
  echo "$label: path exists"
else
  echo "$label: path missing"
fi
echo "$label: getFlake in a new process: $("$nixbin"/nix-instantiate "${x[@]}" --eval \
  --expr "(builtins.getFlake \"$path\").answer" 2>&1 | tail -n 1)"
