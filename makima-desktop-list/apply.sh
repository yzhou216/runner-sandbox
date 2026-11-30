#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Applies the change of this session to v0.10.3 alone and together with
# cyber-sushi/makima#67 and #68, in every order, with patch -p1 as nixpkgs
# does and with git apply, which allows no fuzz.  It fails if a diff does
# not apply, needs fuzz, or if two orders of the same diffs give different
# trees, and checks that GitHub merges the branches without conflicts.
#
# Usage: apply.sh <result directory>
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath -m "$1")
mkdir -p "$out"
src=$(mktemp -d)/makima
"$here/fetch.sh" "$src" "$out"
read_value() { grep -v '^#' "$here/commits" | grep "^$1 " | cut -d' ' -f2; }
base=$(read_value base)

r=$out/results.md
echo "### apply" >"$r"
status=0
for order in "pr" "67 pr" "pr 67" "68 pr" "pr 68" \
  "67 68 pr" "67 pr 68" "pr 67 68" "68 67 pr" "68 pr 67" "pr 68 67" "67 68" "68 67"; do
  for tool in patch git; do
    t=$(mktemp -d)
    git -C "$src" archive "$base" | tar -x -C "$t"
    ok=yes
    for d in $order; do
      if [ $tool = patch ]; then
        patch -d "$t" -p1 --no-backup-if-mismatch <"$out/$d.diff" >"$t.log" 2>&1 || ok=no
        cat "$t.log" >>"$out/patch-${order// /-}.log"
        ! grep -qi 'fuzz\|reject\|FAILED' "$t.log" || ok=no
      else
        git -C "$t" apply --whitespace=nowarn "$out/$d.diff" 2>>"$out/git-${order// /-}.log" || ok=no
      fi
    done
    tree=$(cd "$t" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-12)
    echo "- \`$order\` with $tool: applied cleanly $ok, tree $tree" | tee -a "$r"
    echo "${order// /-} $tool $tree" >>"$out/trees"
    [ $ok = yes ] || status=1
    rm -rf "$t" "$t.log"
  done
done
# Orders of the same diffs give the same tree
key_of() { tr '-' '\n' <<<"$1" | sort | paste -sd-; }
declare -A trees=()
while read -r order _ tree; do
  k=$(key_of "$order")
  trees[$k]="${trees[$k]:-} $tree"
done <"$out/trees"
for k in $(printf '%s\n' "${!trees[@]}" | sort); do
  n=$(tr ' ' '\n' <<<"${trees[$k]}" | grep . | sort -u | wc -l)
  echo "- trees of every order of $k: $n distinct" | tee -a "$r"
  [ "$n" = 1 ] || status=1
done
# Three-way merges of the branches, as GitHub tests mergeability
git -C "$src" config user.name apply && git -C "$src" config user.email apply@localhost
for other in 67 68; do
  if git -C "$src" merge-tree --write-tree "$(read_value pr)" "$(read_value "$other")" >"$out/merge-$other.log" 2>&1; then
    echo "- merge of the change with #$other: clean" | tee -a "$r"
  else
    echo "- merge of the change with #$other: **conflicts**" | tee -a "$r"
    status=1
  fi
done
exit "$status"
