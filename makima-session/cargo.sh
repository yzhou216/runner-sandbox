#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds one variant of makima 0.10.3 and checks it: cargo build, test,
# clippy, rustfmt on stable and nightly, and smoke.sh.  The variant names
# the diffs applied to v0.10.3 with patch -p1, in order, as nixpkgs
# applies the patches of an override:
#
#   base           v0.10.3 alone
#   pr             the change of this session
#   67             cyber-sushi/makima#67 alone
#   67-pr          #67, then the change of this session
#   pr-67          the change of this session, then #67
#
# Usage: cargo.sh <variant> <result directory>
set -euo pipefail
export CARGO_TERM_COLOR=never

here=$(cd "$(dirname "$0")" && pwd)
variant=$1
out=$(realpath -m "$2")
mkdir -p "$out"
read_value() { grep -v '^#' "$here/commits" | grep "^$1 " | cut -d' ' -f2; }
base=$(read_value base)
pr=$(read_value pr)
pr67=$(read_value 67)

src=$(mktemp -d)/makima
git clone --quiet https://github.com/cyber-sushi/makima "$src"
git -C "$src" fetch --quiet https://github.com/yzhou216/makima "$pr" "$pr67"
git -C "$src" checkout --quiet "$base"
git -C "$src" diff "$base" "$pr" >"$out/pr.diff"
git -C "$src" diff "$base" "$pr67" >"$out/67.diff"

case $variant in
  base) diffs=() ;;
  pr) diffs=(pr) ;;
  67) diffs=(67) ;;
  67-pr) diffs=(67 pr) ;;
  pr-67) diffs=(pr 67) ;;
  *) echo "unknown variant $variant" >&2; exit 2 ;;
esac
for d in "${diffs[@]}"; do
  echo "== patch -p1 < $d.diff" | tee -a "$out/patch.log"
  patch -d "$src" -p1 --no-backup-if-mismatch <"$out/$d.diff" | tee -a "$out/patch.log"
done
git -C "$src" diff --stat | tee "$out/tree.stat"
git -C "$src" diff >"$out/tree.diff"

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
# Upstream CI runs this clippy without -D warnings; count the warnings
cargo clippy --locked --all-features --workspace --tests --no-deps --message-format=short \
  >"$out/clippy.log" 2>&1 || status=1
grep -E '^src/[^:]+:[0-9]+:[0-9]+: (warning|error)' "$out/clippy.log" |
  sed -E 's/^([^:]+):[0-9]+:[0-9]+: /\1: /' | sort | uniq -c | sort -rn >"$out/clippy.counts" || true
echo "- clippy: $(grep -cE '^src/[^:]+:[0-9]+:[0-9]+: warning' "$out/clippy.log" || true) warnings, $(grep -cE '^src/[^:]+:[0-9]+:[0-9]+: error' "$out/clippy.log" || true) errors" >>"$r"
# Formatting, which upstream checks with stable on main and nightly on
# pull requests; base shows whether upstream itself is clean
fmt_status=0
check fmt-stable cargo fmt --check || fmt_status=1
check fmt-nightly cargo +nightly fmt --check || fmt_status=1
if [ "$variant" != base ]; then
  status=$((status | fmt_status))
fi
# Without the change of this session, makima exits without a session type
if [ "$variant" = base ] || [ "$variant" = 67 ]; then
  check smoke "$here/smoke.sh" target/debug/makima "$out/smoke" base || status=1
else
  check smoke "$here/smoke.sh" target/debug/makima "$out/smoke" || status=1
fi
cat "$r"
exit "$status"
