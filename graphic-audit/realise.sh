#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds nixosConfigurations.router of the flake at graphic-audit/rev,
# mostly by substituting from the binary caches, and records the exact
# runtime closure of the system with the reasons that it holds each
# graphical library, from nix why-depends.  realise.nix works around
# two build failures of the system.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=${RESULTS:-$PWD/results}
work=${WORK:-$(mktemp -d)}
rev=$(grep -v '^#' "$here/rev" | tr -d '[:space:]')
mkdir -p "$out/why"

git clone --quiet https://gitlab.com/yiyuz/flake.git "$work/flake"
git -C "$work/flake" -c advice.detachedHead=false checkout --quiet "$rev"
# graphic-audit/flake.patch, if it holds a diff, goes on top of rev, for
# commits that are not in the repository
if grep -q '^diff --git ' "$here/flake.patch" 2>/dev/null; then
  git -C "$work/flake" apply --index --whitespace=nowarn "$here/flake.patch"
  git -C "$work/flake" -c user.name=graphic-audit -c user.email=graphic-audit@localhost \
    commit --quiet -m "graphic-audit: flake.patch"
fi
flake=$work/flake

status=0
timeout "${BUILD_MINUTES:-150}m" nix build --impure --keep-going --out-link "$work/result" \
  --expr "import $here/realise.nix { flakePath = \"$flake\"; }" >"$out/build.log" 2>&1 || status=$?
echo "nix build exited with $status"
tail -n 40 "$out/build.log"
[ -e "$work/result" ] || exit 0

top=$(readlink -f "$work/result")
echo "$top" >"$out/toplevel.txt"
nix path-info -r "$top" >"$out/closure.txt"
nix path-info -r --json "$top" >"$out/closure.json"
wc -l <"$out/closure.txt"

markers='/[0-9a-z]{32}-(libx11-[0-9]|libxcb-[0-9]|wayland-[0-9]|gtk\+3-|gtk4-|gtk\+-2\.|qt[a-z0-9]*-[56]\.|mesa-|libgbm-|libglvnd-|sdl2-compat-|sdl3-|sdl2-|webkitgtk|electron-)'
grep -iE "$markers" "$out/closure.txt" | grep -vE '\.drv$' >"$out/markers.txt" || true
cat "$out/markers.txt"
while read -r m; do
  nix why-depends "$top" "$m" >"$out/why/$(basename "$m").txt" 2>&1 || true
  nix-store -q --referrers "$m" | grep -Fxf "$out/closure.txt" \
    >"$out/why/$(basename "$m").referrers" || true
done <"$out/markers.txt"

# Builds from experiments.nix
exp() { # attribute
  nix build --impure --keep-going --print-out-paths --no-link \
    --expr "(import $here/experiments.nix { flakePath = \"$flake\"; }).$1" 2>"$out/exp/$1.err"
}
mkdir -p "$out/exp"
for e in ffmpegSamePrio ffmpegLowPrio racketSamePrio racketLowPrio javaLowPrio neovimLowPrio; do
  if p=$(exp "$e"); then
    for b in ffmpeg ffplay racket drracket java nvim; do
      if [ -e "$p/bin/$b" ]; then echo "$e bin/$b -> $(readlink "$p/bin/$b")"; fi
    done
    echo "$e colliding subpaths: $(nix log "$p" 2>/dev/null | grep -c 'colliding subpath' || true)"
  else
    echo "$e failed"; tail -n 5 "$out/exp/$e.err"
  fi
done | tee "$out/exp/collisions.txt"
for e in neovimNoWayland jdtlsHeadless ghc geoclueNoAgent t3codeUnitNox; do
  if p=$(exp "$e"); then
    echo "$e $p"
    nix path-info -r $p >"$out/exp/$e.closure"
    grep -iE "$markers" "$out/exp/$e.closure" || echo "  no graphical markers in $(wc -l <"$out/exp/$e.closure") paths"
  else
    echo "$e failed"; tail -n 20 "$out/exp/$e.err"
  fi
done | tee "$out/exp/variants.txt"
