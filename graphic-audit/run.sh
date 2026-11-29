#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Evaluates nixosConfigurations.router of the flake at graphic-audit/rev
# with eval.nix, then finds the graphical libraries in the runtime
# closures of what it installs from the binary caches with closures.py,
# without building anything.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=${RESULTS:-$PWD/results}
work=${WORK:-$(mktemp -d)}
rev=$(grep -v '^#' "$here/rev" | tr -d '[:space:]')
mkdir -p "$out"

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

ev() { # part
  local t0=$SECONDS
  if nix eval --impure --json --show-trace --expr \
    "import $here/eval.nix { flakePath = \"$flake\"; part = \"$1\"; }" \
    >"$out/eval-$1.json" 2>"$out/eval-$1.err"; then
    echo "eval $1: ok in $((SECONDS - t0))s"
  else
    echo "eval $1: failed in $((SECONDS - t0))s"
    tail -n 30 "$out/eval-$1.err"
  fi
}

# The first evaluation fetches the inputs, which the others then share
ev main
ev variants &
pid=$!
ev enabled
wait "$pid"

attr="$flake#nixosConfigurations.router.config.system.build.toplevel"
nix build --impure --dry-run "$attr" 2>"$out/dry-run.txt" || true
grep -E 'will be (built|fetched)' "$out/dry-run.txt" || true

# Derivations of the system and of the candidate variants, for the paths
# that no binary cache has
jq -r '.. | objects | .drvPath? // empty' "$out/eval-main.json" "$out/eval-variants.json" \
  | sort -u >"$out/drvpaths.txt" || true
mapfile -t drvpaths <"$out/drvpaths.txt"
nix derivation show -r "${drvpaths[@]}" >"$work/drvs.json" 2>"$out/drvs.err" || true
ls -l "$work/drvs.json"

python3 -I "$here/closures.py" "$out" "$work/drvs.json"

# Proposed definitions, variants for macOS, and galago today
nix eval --impure --json --expr "import $here/extra.nix { flakePath = \"$flake\"; }" \
  >"$out/extra.json" 2>"$out/extra.err" || tail -n 30 "$out/extra.err"
jq -r '.darwin.packages | to_entries[] |
  "\(.key) \((.value | if type == "object" then .out else null end) // "-")"' "$out/extra.json" |
  while read -r attr path; do
    h=$(basename "$path" | cut -c1-32)
    where=none
    for c in https://cache.nixos.org https://nix-community.cachix.org https://yzhou216.cachix.org; do
      if curl -sfo /dev/null "$c/$h.narinfo"; then where=$c; break; fi
    done
    echo "$attr $path $where"
  done | tee "$out/darwin-cache.txt"
