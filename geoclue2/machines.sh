#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Evaluates galago and router of gitlab.com/yiyuz/flake at FLAKE_REV with
# machines.nix, lists the derivations of each system that depend on
# geoclue2, lists what each candidate router configuration adds to the
# derivations of router, and builds the geoclue that each candidate runs
# to check its runtime closure for GTK 3.  Results go to results/machines.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=$PWD/results/machines
mkdir -p "$out"

git clone -q https://gitlab.com/yiyuz/flake.git flake
git -C flake -c advice.detachedHead=false checkout -q "$FLAKE_REV"
expr="import $here/machines.nix { flakePath = \"git+file://$PWD/flake?rev=$FLAKE_REV\"; }"

nix eval --impure --json --expr "($expr).galagoSettings" | jq . | tee "$out/galago-settings.json"
nix eval --impure --json --expr "($expr).routerSettings" | jq . | tee "$out/router-settings.json"
nix eval --impure --json --expr "($expr).galagoPolkit" | tee "$out/galago-polkit.json"
nix eval --impure --json --expr "($expr).drvs" | jq . | tee "$out/drvs.json"
drv() { jq -r ".$1" "$out/drvs.json"; }
names() { sed -E 's|^/nix/store/[0-9a-z]{32}-||; s|\.drv$||' | sort; }

closure() { # name, derivation
  nix-store -qR "$2" | sort >"$out/$1.drvs"
}
dependents() { # name, closure name, derivation of geoclue
  nix-store -q --referrers-closure "$3" | sort | comm -12 - "$out/$2.drvs" >"$out/$1.dependents"
  nix-store -q --referrers "$3" | sort | comm -12 - "$out/$2.drvs" >"$out/$1.direct"
  echo "== $1: $(wc -l <"$out/$1.dependents") derivations of $2 depend on $(basename "$3"), $(wc -l <"$out/$1.direct") of them directly"
  names <"$out/$1.direct"
  echo "-- all of them"
  names <"$out/$1.dependents"
}

closure galago "$(drv galago)"
closure router "$(drv router)"
dependents galago-geoclue2 galago "$(drv galagoGeoclue2)" | tee "$out/galago-geoclue2.txt"
dependents galago-geoclue2-with-demo-agent galago "$(drv galagoGeoclue2WithDemoAgent)" |
  tee "$out/galago-geoclue2-with-demo-agent.txt"
dependents router-geoclue2 router "$(drv routerGeoclue2)" | tee "$out/router-geoclue2.txt"
dependents router-geoclue2-with-demo-agent router "$(drv routerGeoclue2WithDemoAgent)" |
  tee "$out/router-geoclue2-with-demo-agent.txt"
echo "galago module package: $(drv galagoModulePackage)"
echo "router module package: $(drv routerModulePackage)"

# What each candidate adds to the derivations of router, that is, what
# router would build that it does not build today
for v in routerOverlay routerOverlayAgentOff routerPackageOptionAndAgent; do
  closure "$v" "$(drv "$v")"
  echo "== $v adds $(comm -13 "$out/router.drvs" "$out/$v.drvs" | wc -l) derivations:"
  comm -13 "$out/router.drvs" "$out/$v.drvs" | names
done | tee "$out/router-candidates.txt"

# The geoclue that each candidate runs, and whether it holds GTK 3
status=0
{
for v in base overlay overlayAgentOff packageOption packageOptionAndAgent; do
  for part in package agentUnit; do
    echo "== $v $part"
    if p=$(nix build --impure --no-link --print-out-paths --expr "($expr).geoclue.$v.$part" 2>"$out/$v-$part.log"); then
      echo "$p"
      if [ "$part" = agentUnit ]; then grep ExecStart "$p/automatic-timezoned-geoclue-agent.service"; fi
      nix path-info -r $p >"$out/$v-$part.closure"
      grep -E -- '-(geoclue|gtk\+3|librsvg|libnotify)-' "$out/$v-$part.closure" || true
      if grep -qE -- '-gtk\+3-' "$out/$v-$part.closure"; then echo "gtk3: yes"; else echo "gtk3: no"; fi
    else
      echo "failed"
      tail -n 30 "$out/$v-$part.log"
      status=1
    fi
  done
done
} >"$out/router-geoclue.txt" 2>&1
cat "$out/router-geoclue.txt"
exit "$status"
