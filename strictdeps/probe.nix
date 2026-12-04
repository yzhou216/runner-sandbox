# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds every attribute listed in batches/<batch>.txt with strictDeps = true
# at nixpkgs revision rev, and compares each result with the cached build
# without strictDeps: the direct references of every output, and the files of
# every output except debug.  A report that holds lines starting with < (only
# in the cached build) or > (only in the strict build) prints as
# STRICTDEPS-DIFF, otherwise the probe prints STRICTDEPS-SAME.
{
  batch,
  rev,
  system ? builtins.currentSystem,
}:
let
  pkgs = import (builtins.fetchTarball "https://github.com/NixOS/nixpkgs/archive/${rev}.tar.gz") {
    inherit system;
    config = {
      allowUnfree = true;
      allowInsecurePredicate = _: true;
    };
  };
  inherit (pkgs) lib;

  attrs = lib.filter (a: a != "") (
    lib.splitString "\n" (builtins.readFile (./batches + "/${batch}.txt"))
  );

  get = a: lib.getAttrFromPath (lib.splitString "." a) pkgs;
  strictOf = a: (get a).overrideAttrs { strictDeps = true; };
  outs = d: map (o: d.${o}) d.outputs;

  cmp =
    a:
    let
      lax = get a;
      strict = strictOf a;
    in
    pkgs.runCommand "strictdeps-cmp-${lib.replaceStrings [ "." ] [ "-" ] a}"
      {
        __structuredAttrs = true;
        exportReferencesGraph = {
          laxGraph = outs lax;
          strictGraph = outs strict;
        };
        laxOuts = lib.genAttrs lax.outputs (o: "${lax.${o}}");
        strictOuts = lib.genAttrs strict.outputs (o: "${strict.${o}}");
        nativeBuildInputs = [ pkgs.buildPackages.jq ];
        attrName = a;
      }
      ''
        out=''${outputs[out]}
        norm() { sed -E 's|/nix/store/[a-z0-9]{32}-||'; }
        refs() {
          jq -r --arg g "$1" --arg o "$2" \
            '(.[$o] | [.[]]) as $paths
             | .[$g][] | select(.path as $p | $paths | index($p))
             | .references[]' "$NIX_ATTRS_JSON_FILE" | norm | sort -u
        }
        refs laxGraph laxOuts > lax-refs
        refs strictGraph strictOuts > strict-refs
        {
          echo "== $attrName references (lax vs strict)"
          diff lax-refs strict-refs || true
          for o in $(jq -r '.laxOuts | keys[]' "$NIX_ATTRS_JSON_FILE"); do
            [ "$o" = debug ] && continue
            l=$(jq -r --arg o "$o" '.laxOuts[$o]' "$NIX_ATTRS_JSON_FILE")
            s=$(jq -r --arg o "$o" '.strictOuts[$o] // empty' "$NIX_ATTRS_JSON_FILE")
            [ -n "$s" ] || { echo "> missing output $o"; continue; }
            (cd "$l" && find . -printf '%y %P\n' | sort) > lax-files
            (cd "$s" && find . -printf '%y %P\n' | sort) > strict-files
            echo "== $attrName files of output $o (lax vs strict)"
            diff lax-files strict-files | head -n 60 || true
          done
        } > report
        if grep -q '^[<>]' report; then
          sed 's/^/STRICTDEPS-DIFF /' report
        else
          echo "STRICTDEPS-SAME $attrName"
        fi
        mkdir -p "$out"
        cp report lax-refs strict-refs "$out"/
      '';
in
{
  # A list, since nix-build skips attribute names that contain dots
  probes = map cmp attrs;
  info = lib.genAttrs attrs (a: {
    strict = (strictOf a).drvPath;
    cmp = (cmp a).drvPath;
    cmpOut = (cmp a).outPath;
  });
}
