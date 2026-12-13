# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Instantiates a slice of the attribute paths that list.nix wrote and returns
# the derivations, skipping paths that do not evaluate.
{
  nixpkgs,
  system,
  pathsFile,
  from,
  count,
}:
let
  pkgs = import ./pkgs.nix { inherit nixpkgs system; };
  inherit (pkgs) lib;
  one =
    path:
    let
      r = builtins.tryEval (
        let
          d = lib.attrByPath path null pkgs;
          ok = lib.isDerivation d && builtins.isString d.drvPath;
        in
        if ok then [ d ] else [ ]
      );
    in
    if r.success then r.value else [ ];
in
lib.concatMap one (lib.sublist from count (lib.importJSON pathsFile))
