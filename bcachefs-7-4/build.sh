#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the bcachefs module, the tree of kernel modules, and the initrd
# of galago and router, and the system of router, from the flake at the
# commit in flake-check/base with the commits of flake-check/series on
# top.  With `updated`, it runs `nix flake update` first, as the cache
# warmer of the flake does, so that linuxPackages_testing is that of
# Nixpkgs master now.  Every build and evaluation uses --impure, as the
# flake always does.  The bcachefs module is then checked for its
# vermagic, its place in modules.dep, its symbols against the kernel,
# and its presence in the initrd.
#
# Usage: build.sh locked|updated
set -euo pipefail

inputs=${1:?locked or updated}
here=$(cd "$(dirname "$0")" && pwd)
out=${RESULTS:-$PWD/results}
work=${WORK:-$(mktemp -d)}
url=${FLAKE_URL:-https://gitlab.com/yiyuz/flake.git}
base=$(grep -v '^#' "$here/../flake-check/base" | tr -d '[:space:]')
mkdir -p "$out"

git config --global user.name flake-check
git config --global user.email flake-check@localhost
git config --global advice.detachedHead false

git clone --quiet "$url" "$work/flake"
git -C "$work/flake" checkout --quiet -b candidate "$base"
for p in "$here"/../flake-check/series/*.patch; do
  git -C "$work/flake" am --quiet "$p"
done
cd "$work/flake"
git log --format='%h %s' -3 >"$out/commits.txt"

if [ "$inputs" = updated ]; then
  nix flake update >"$out/update.log" 2>&1
  git diff --stat flake.lock >>"$out/update.log"
  cp flake.lock "$out/flake.lock.updated"
fi
nixpkgs_rev=$(jq -r '.nodes[.nodes.root.inputs.nixpkgs].locked | "\(.rev) (\(.lastModified | todate))"' flake.lock)

r=$out/results.md
{
  echo "## bcachefs on Linux 7.4 ($inputs inputs)"
  echo
  echo "Flake: $(head -n 1 "$out/commits.txt"), on $base."
  echo "nixpkgs: $nixpkgs_rev."
  echo
} >"$r"

status=0
fail() { # message
  status=1
  echo "- **$1**" >>"$r"
}

# Evaluates an attribute of the flake, or prints `(evaluation failed)`
ev() { # nix eval arguments
  nix eval --impure "$@" 2>>"$out/eval.log" || echo "(evaluation failed)"
}

# Versions and the patches of the module, for each machine
for h in galago router; do
  a=".#nixosConfigurations.$h.config"
  kv=$(ev --raw "$a.boot.kernelPackages.kernel.version")
  kd=$(ev --raw "$a.boot.kernelPackages.kernel.modDirVersion")
  mn=$(ev --raw "$a.boot.bcachefs.modulePackage.name")
  mp=$(ev --json "$a.boot.bcachefs.modulePackage.patches" |
    jq -r 'map(sub("^/nix/store/[a-z0-9]{32}-"; "")) | join(", ")' 2>/dev/null || echo "(evaluation failed)")
  extra=$(ev --json "$a.boot.extraModulePackages" --apply 'map (p: p.name)')
  echo "$kd" >"$out/$h.modDirVersion"
  {
    echo "- $h: kernel $kv (modDirVersion $kd); module \`$mn\`, patches: $mp"
    echo "  - boot.extraModulePackages: \`$extra\`"
  } >>"$r"
done
echo >>"$r"

# Builds one installable and records its outcome, time, and what it
# built rather than substituted
build() { # label installable
  local label=$1 attr=$2 start end
  start=$(date +%s)
  if nix build --impure --keep-going --no-link --print-out-paths -L "$attr" >"$out/$label.paths" 2>"$out/$label.log"; then
    end=$(date +%s)
    echo "- \`$label\`: built in $(((end - start) / 60)) min: \`$(head -n 1 "$out/$label.paths")\`" >>"$r"
  else
    end=$(date +%s)
    status=1
    {
      echo "- \`$label\`: **failed** after $(((end - start) / 60)) min; last lines:"
      echo
      echo '```'
      grep -E '(^|> ).*error' "$out/$label.log" | tail -n 30
      echo '...'
      grep -v '^\s*$' "$out/$label.log" | tail -n 15
      echo '```'
      echo
    } >>"$r"
  fi
  local built
  built=$(grep -oE "building '/nix/store/[a-z0-9]{32}-[^']*'" "$out/$label.log" |
    sed -E "s#building '/nix/store/[a-z0-9]{32}-##; s#'##" | tr '\n' ' ' || true)
  [ -n "$built" ] && echo "  - built here rather than substituted: $built" >>"$r"
  return 0
}

echo "### Builds" >>"$r"
echo >>"$r"
for h in galago router; do
  build "$h-module" ".#nixosConfigurations.$h.config.boot.bcachefs.modulePackage"
done
for h in galago router; do
  build "$h-modules-tree" ".#nixosConfigurations.$h.config.system.modulesTree"
done
for h in galago router; do
  build "$h-initrd" ".#nixosConfigurations.$h.config.system.build.initialRamdisk"
done
build router-toplevel ".#nixosConfigurations.router.config.system.build.toplevel"
echo >>"$r"

# Checks of the module in each machine's outputs
echo "### Checks" >>"$r"
echo >>"$r"
for h in galago router; do
  kd=$(cat "$out/$h.modDirVersion")
  mod=$(head -n 1 "$out/$h-module.paths" 2>/dev/null || true)
  tree=$(head -n 1 "$out/$h-modules-tree.paths" 2>/dev/null || true)
  initrd=$(head -n 1 "$out/$h-initrd.paths" 2>/dev/null || true)
  if [ -n "$mod" ]; then
    ko=$(find "$mod" \( -name bcachefs.ko -o -name 'bcachefs.ko.[gx]z' -o -name bcachefs.ko.zst \) | head -n 1)
    if [ -n "$ko" ]; then
      vm=$(nix shell --quiet nixpkgs#kmod -c modinfo -F vermagic "$ko" 2>&1 || true)
      echo "- $h: \`${ko#"$mod"/}\`, vermagic \`$vm\`" >>"$r"
      [ "${vm%% *}" = "$kd" ] || fail "$h: vermagic of bcachefs.ko is not $kd"
    else
      fail "$h: no bcachefs.ko in $mod"
    fi
  fi
  if [ -n "$tree" ]; then
    if grep -q 'bcachefs\.ko' "$tree/lib/modules/$kd/modules.dep"; then
      echo "- $h: modules.dep of the tree: \`$(grep 'bcachefs\.ko' "$tree/lib/modules/$kd/modules.dep" | head -n 1)\`" >>"$r"
    else
      fail "$h: bcachefs.ko is missing from modules.dep of $tree"
    fi
    # Symbols that the module needs and neither the kernel nor another
    # module of the tree exports
    kernel=$(nix build --impure --no-link --print-out-paths ".#nixosConfigurations.$h.config.system.build.kernel" 2>/dev/null || true)
    if [ -f "$kernel/System.map" ]; then
      nix shell --quiet nixpkgs#kmod -c depmod -n -e -F "$kernel/System.map" -b "$tree" "$kd" >/dev/null 2>"$out/$h-depmod.log" || true
      if grep -i 'bcachefs' "$out/$h-depmod.log" | grep -qi 'unknown symbol'; then
        fail "$h: depmod finds unknown symbols in bcachefs.ko"
        grep -i 'bcachefs' "$out/$h-depmod.log" | head -n 20 | sed 's/^/  /' >>"$r"
      else
        echo "- $h: depmod -e against System.map finds no unknown symbols in bcachefs.ko ($(grep -c . "$out/$h-depmod.log" || true) lines of depmod output in all)" >>"$r"
      fi
    else
      echo "- $h: no System.map in \`$kernel\`; symbols not checked" >>"$r"
    fi
  fi
  if [ -n "$initrd" ]; then
    f=$initrd/initrd
    [ -f "$f" ] || f=$initrd
    # The main archive, after any uncompressed early ones
    python3 -I "$here/initrd-main.py" "$f" "$work/$h-initrd-main" 2>"$out/$h-initrd.list.err" || true
    if nix shell --quiet nixpkgs#libarchive -c bsdtar -tf "$work/$h-initrd-main" >"$out/$h-initrd.list" 2>>"$out/$h-initrd.list.err"; then
      if grep -q 'bcachefs\.ko' "$out/$h-initrd.list"; then
        echo "- $h: initrd holds \`$(grep 'bcachefs\.ko' "$out/$h-initrd.list" | head -n 1)\`" >>"$r"
      else
        fail "$h: bcachefs.ko is missing from the initrd"
      fi
    else
      fail "$h: could not list the initrd: $(tail -n 3 "$out/$h-initrd.list.err")"
    fi
  fi
done
exit "$status"
