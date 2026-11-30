#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Checks out nixpkgs for the variant named by the first argument: base is
# NIXPKGS_REV, demo-agent and polkit are the commits of the fork on top of
# it, and both is the two together.  The tree goes to ./nixpkgs without
# .git, so that every variant has the same NixOS revision and derivations
# differ only by the change.  Then it evaluates eval.nix, runs the NixOS
# test of tests.nix and nixosTests.geoclue2 under KVM, and checks the
# formatting as the CI of nixpkgs does.  Results go to results/<variant>.
# Every step runs; the script fails at the end if any failed.
set -euo pipefail

variant=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results/$variant
mkdir -p "$out"
status=0

git init -q src
git -C src fetch -q --depth 1 https://github.com/NixOS/nixpkgs "$NIXPKGS_REV"
git -C src fetch -q --depth 2 https://github.com/yzhou216/nixpkgs "$DEMO_AGENT_REV" "$POLKIT_REV"
for rev in "$DEMO_AGENT_REV" "$POLKIT_REV"; do
  test "$(git -C src rev-parse "$rev^")" = "$NIXPKGS_REV"
  git -C src log -1 --format='%H %an <%ae>%n%B' "$rev" | tee -a "$out/commits.txt"
done
case $variant in
  base) rev=$NIXPKGS_REV ;;
  demo-agent) rev=$DEMO_AGENT_REV ;;
  polkit) rev=$POLKIT_REV ;;
  both) rev=$DEMO_AGENT_REV ;;
esac
git -C src -c advice.detachedHead=false checkout -q "$rev"
if [ "$variant" = both ]; then
  git -C src diff "$NIXPKGS_REV" "$POLKIT_REV" | git -C src apply --index
  git -C src -c user.name=sandbox -c user.email=sandbox@localhost commit -q -m both
fi
git -C src diff "$NIXPKGS_REV" HEAD | tee "$out/nixpkgs.diff"
mkdir nixpkgs
git -C src archive HEAD | tar -x -C nixpkgs

build() { # expression, log file
  nix build -L --impure --no-link --print-out-paths --expr "$1" 2>"$2"
}
run_driver() { # name, expression of the driver
  mkdir -p "$out/$1"
  if d=$(build "$2" "$out/$1-driver.log") &&
    "$d/bin/nixos-test-driver" -o "$out/$1" >"$out/$1.log" 2>&1; then
    echo "$1 passed" | tee -a "$out/summary.txt"
  else
    echo "$1 failed" | tee -a "$out/summary.txt"
    tail -n 40 "$out/$1-driver.log"
    tail -n 80 "$out/$1.log"
    status=1
  fi
}

# Evaluation of the configurations
if nix eval --impure --json \
  --expr "removeAttrs (import $here/eval.nix { nixpkgs = \"$PWD/nixpkgs\"; }) [ \"polkitOffPlain\" ]" \
  >"$out/eval.json" 2>"$out/eval.log"; then
  jq . "$out/eval.json"
  echo "eval passed" | tee -a "$out/summary.txt"
else
  echo "eval failed" | tee -a "$out/summary.txt"
  tail -n 40 "$out/eval.log"
  status=1
fi

# The error of a plain `security.polkit.enable = false`, if any
nix eval --impure --expr "(import $here/eval.nix { nixpkgs = \"$PWD/nixpkgs\"; }).polkitOffPlain" \
  >"$out/polkit-off.log" 2>&1 || true
cat "$out/polkit-off.log"

# NixOS test of automatic-timezoned, outside the build sandbox, so that
# what it copies from the machines stays when it fails
run_driver test "(import $here/tests.nix { nixpkgs = \"$PWD/nixpkgs\"; variant = \"$variant\"; }).driver"
if [ -f "$out/test/report.json" ]; then jq . "$out/test/report.json"; fi

# nixosTests.geoclue2, run for real rather than substituted
run_driver geoclue2 "(import \"$PWD/nixpkgs\" { system = \"x86_64-linux\"; }).nixosTests.geoclue2.driver"

# Formatting, as the CI of nixpkgs checks it
if nix-build nixpkgs/ci -A fmt.check --no-out-link >"$out/fmt.log" 2>&1; then
  echo "fmt passed" | tee -a "$out/summary.txt"
else
  echo "fmt failed" | tee -a "$out/summary.txt"
  tail -n 40 "$out/fmt.log"
  status=1
fi

cat "$out/summary.txt"
exit "$status"
