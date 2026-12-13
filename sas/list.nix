# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Lists the attribute paths of every derivation that nix-env and Hydra see:
# top-level derivations and those in sets marked recurseForDerivations.
{
  nixpkgs,
  system,
}:
let
  pkgs = import ./pkgs.nix { inherit nixpkgs system; };
  inherit (pkgs) lib;
  kind =
    depth: v:
    if lib.isDerivation v then
      "drv"
    else if depth > 0 && builtins.isAttrs v && (v.recurseForDerivations or false) == true then
      "set"
    else
      "none";
  walk =
    depth: path: set:
    lib.concatLists (
      lib.mapAttrsToList (
        n: v:
        let
          p = path ++ [ n ];
          r = builtins.tryEval (kind depth v);
        in
        if !r.success then
          [ ]
        else if r.value == "drv" then
          [ p ]
        else if r.value == "set" then
          walk (depth - 1) p v
        else
          [ ]
      ) set
    );
in
walk 3 [ ] pkgs
