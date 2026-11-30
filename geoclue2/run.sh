#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Fetches nixpkgs at NIXPKGS_REV into ./nixpkgs, applies the variant named
# by the first argument (base applies nothing), then records the closures
# of geoclue2 and of the systems in tests.nix and runs the NixOS tests.
# Results go to results/<variant>.  Every step runs; the script fails at
# the end if any failed.
set -euo pipefail

variant=$1
here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results/$variant
mkdir -p "$out"
status=0

git init -q nixpkgs
git -C nixpkgs fetch -q --depth 1 https://github.com/NixOS/nixpkgs "$NIXPKGS_REV"
git -C nixpkgs -c advice.detachedHead=false checkout -q FETCH_HEAD
if [ "$variant" != base ]; then
  git -C nixpkgs apply "$here/patches/$variant.patch"
fi
git -C nixpkgs diff >"$out/nixpkgs.diff"

expr="import $here/tests.nix { nixpkgs = $PWD/nixpkgs; }"
build() { # attribute, log file
  nix build -L --impure --no-link --print-out-paths --expr "($expr).$1" 2>"$2"
}
gtk3=$(nix eval --impure --raw --expr "($expr).gtk3.out.outPath")
echo "$gtk3" >"$out/gtk3.path"

closure() { # name, store path
  local name=$1 path=$2
  echo "$path" >"$out/$name.path"
  nix path-info -rS "$path" | sort -k2 -n >"$out/$name.closure"
  echo "$name: $(wc -l <"$out/$name.closure") paths, closure $(nix path-info -S "$path" | awk '{print $2}') bytes" |
    tee -a "$out/summary.txt"
  if grep -qF "$gtk3" "$out/$name.closure"; then
    echo "  gtk3 in closure" | tee -a "$out/summary.txt"
    nix why-depends --all "$path" "$gtk3" >"$out/$name.why-gtk3" 2>&1 || true
  else
    echo "  no gtk3" | tee -a "$out/summary.txt"
  fi
  grep -oE '/nix/store/[0-9a-z]{32}-(geoclue|libnotify|gdk-pixbuf|librsvg|gtk)[^ ]*' "$out/$name.closure" |
    sed 's/^/  /' | tee -a "$out/summary.txt" || true
}

# geoclue2 and geoclue2-with-demo-agent, and what their wrappers set
for attr in geoclue2 geoclue2-with-demo-agent; do
  if p=$(build "$attr.out" "$out/$attr.log"); then
    closure "$attr" "$p"
    nix-store -q --references "$p" >"$out/$attr.references"
    find "$p" -type f -name '.*-wrapped' | sort >"$out/$attr.wrapped"
    while read -r w; do
      wrapper=$(dirname "$w")/$(basename "$w" | sed 's/^\.//; s/-wrapped$//')
      echo "== $wrapper"
      strings -n 6 "$wrapper" | grep -E 'XDG_DATA_DIRS|GIO_EXTRA_MODULES|GDK_PIXBUF|GSETTINGS|GI_TYPELIB|/nix/store' | sort -u
    done <"$out/$attr.wrapped" >"$out/$attr.wrappers"
  else
    echo "$attr failed to build" | tee -a "$out/summary.txt"
    tail -n 40 "$out/$attr.log"
    status=1
  fi
done

# Closures of the installable systems
for m in agentOn agentOff agentOffWhitelisted noAgents; do
  if p=$(build "systems.$m" "$out/system-$m.log"); then
    closure "system-$m" "$p"
  else
    echo "system $m failed to build" | tee -a "$out/summary.txt"
    tail -n 40 "$out/system-$m.log"
    status=1
  fi
done

# NixOS tests, under KVM.  The test of tests.nix runs its driver outside
# the build sandbox, so that what it copies from the machines stays when
# it fails.
mkdir -p "$out/test"
if d=$(build test.driver "$out/test-driver.log") &&
  "$d/bin/nixos-test-driver" -o "$out/test" >"$out/test.log" 2>&1; then
  echo "test passed" | tee -a "$out/summary.txt"
else
  echo "test failed" | tee -a "$out/summary.txt"
  tail -n 40 "$out/test-driver.log"
  status=1
fi
grep -E '^\{|^  "|^\}|assert|Error|error' "$out/test.log" | tail -n 80 || true
if [ -f "$out/test/report.json" ]; then cat "$out/test/report.json"; fi

if p=$(build upstreamTest "$out/upstreamTest.log"); then
  echo "upstreamTest passed: $p" | tee -a "$out/summary.txt"
else
  echo "upstreamTest failed" | tee -a "$out/summary.txt"
  tail -n 40 "$out/upstreamTest.log"
  status=1
fi

cat "$out/summary.txt"
exit "$status"
