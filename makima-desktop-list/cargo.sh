#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds one variant of makima 0.10.3 and checks it: cargo build, test,
# clippy, rustfmt on stable and nightly, desktop.sh, and smoke.sh.  From
# the session flake/2026-11-30-makima-session-env of the sandbox.  The
# variant names the diffs applied to v0.10.3 with patch -p1, in order and
# joined by dashes, as nixpkgs applies the patches of an override, or is
# `base` for v0.10.3 alone:
#
#   pr   the change of this session
#   67   cyber-sushi/makima#67
#   68   cyber-sushi/makima#68
#
# Usage: cargo.sh <variant> <result directory>
set -euo pipefail
export CARGO_TERM_COLOR=never

here=$(cd "$(dirname "$0")" && pwd)
variant=$1
out=$(realpath -m "$2")
mkdir -p "$out"
src=$(mktemp -d)/makima
"$here/fetch.sh" "$src" "$out"

diffs=()
[ "$variant" = base ] || IFS=- read -r -a diffs <<<"$variant"
for d in "${diffs[@]}"; do
  echo "== patch -p1 < $d.diff" | tee -a "$out/patch.log"
  patch -d "$src" -p1 --no-backup-if-mismatch <"$out/$d.diff" | tee -a "$out/patch.log"
done
if grep -qi 'fuzz' "$out/patch.log" 2>/dev/null; then
  echo "a diff needed fuzz" >&2
  exit 1
fi
git -C "$src" diff --stat | tee "$out/tree.stat"
git -C "$src" diff >"$out/tree.diff"
has() { [[ " ${diffs[*]} " == *" $1 "* ]]; }

cd "$src"
r=$out/results.md
echo "### $variant" >"$r"
status=0
check() {
  local name=$1
  shift
  if "$@" >"$out/$name.log" 2>&1; then
    echo "- $name: passed" >>"$r"
  else
    echo "- $name: **failed**" >>"$r"
    return 1
  fi
}
check build cargo build --locked || status=1
check test cargo test --locked || status=1
# Upstream CI runs this clippy without -D warnings; record each warning
# without its line, for the comparison of variants
cargo clippy --locked --all-features --workspace --tests --no-deps --message-format=short \
  >"$out/clippy.log" 2>&1 || status=1
grep -E '^src/[^:]+:[0-9]+:[0-9]+: (warning|error)' "$out/clippy.log" |
  sed -E 's/^([^:]+):[0-9]+:[0-9]+: /\1: /' | sort >"$out/clippy.warnings" || true
uniq -c "$out/clippy.warnings" | sort -rn >"$out/clippy.counts"
echo "- clippy: $(grep -c ': warning' "$out/clippy.warnings" || true) warnings, $(grep -c ': error' "$out/clippy.warnings" || true) errors" >>"$r"
# Formatting, which upstream checks with stable on main and nightly on
# pull requests; base shows whether upstream itself is clean
fmt_status=0
check fmt-stable cargo fmt --check || fmt_status=1
check fmt-nightly cargo +nightly fmt --check || fmt_status=1
if [ "$variant" != base ]; then
  status=$((status | fmt_status))
fi
if has pr; then desktop=list; else desktop=whole; fi
check desktop "$here/desktop.sh" target/debug/makima "$out/desktop" "$desktop" || status=1
# Without #68, makima exits without a session type
if has 68; then
  check smoke "$here/smoke.sh" target/debug/makima "$out/smoke" "$desktop" || status=1
else
  check smoke "$here/smoke.sh" target/debug/makima "$out/smoke" base || status=1
fi
cat "$r"
exit "$status"
