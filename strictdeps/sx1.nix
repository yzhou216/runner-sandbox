# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Builds the rows of sx1/<batch>.json twice: "before" from the nixpkgs-unstable
# commit chanRev and "after" from chanRev with the tree diff of the row applied
# (roots maps a tree name to its patched source directory).  Both builds get the
# same shim functions for the tools of the row in preUnpack, which print the
# argument vector of each call as one "SX1-ARGV tool [arg] [arg]" line, and the
# before build gets an extra attribute so that it never comes from a cache and
# always has a build log.  Rows with mode "eval" are only instantiated.
{
  batch,
  chanRev,
  roots,
  system ? builtins.currentSystem,
}:
let
  config = {
    allowUnfree = true;
    allowInsecurePredicate = _: true;
  };
  pkgsOf = path: import path { inherit config system; };
  base = pkgsOf (builtins.fetchTarball "https://github.com/NixOS/nixpkgs/archive/${chanRev}.tar.gz");
  inherit (base) lib;
  trees = lib.mapAttrs (_: p: pkgsOf (/. + p)) (builtins.fromJSON roots);
  rows = builtins.fromJSON (builtins.readFile (./sx1 + "/${batch}.json"));

  get = set: a: lib.getAttrFromPath (lib.splitString "." a) set;

  shim = lib.concatMapStrings (t: ''
    ${t}() { printf 'SX1-ARGV ${t}' >&2; printf ' [%s]' "$@" >&2; echo >&2; command ${t} "$@"; }
  '');

  # Attributes added to both sides of a row on top of the shim
  extras = {
    # Two elements, so that the npm hooks have a second flag to drop
    sourcey-flags = _: {
      npmFlags = [
        "--legacy-peer-deps"
        "--no-fund"
      ];
    };
    # A flag with a separate value for the build and test flags, which are unset in the package
    cosmic-flags = _: {
      cargoBuildFlags = [
        "--color"
        "never"
      ];
      cargoTestFlags = [
        "--color"
        "never"
      ];
    };
    # luacheck sets no makeWrapperArgs; two elements show that the wrapper gets both
    luacheck-wrapper = _: {
      makeWrapperArgs = [
        "--set"
        "SX1_MARK"
        "yes"
      ];
    };
  };

  variant =
    pkgs: before: row:
    (get pkgs row.attr).overrideAttrs (
      o:
      (if row.extra == null then { } else extras.${row.extra} o)
      // {
        preUnpack = (o.preUnpack or "") + shim row.tools;
      }
      // lib.optionalAttrs before { SX1_BEFORE = "1"; }
    );

  pair = row: {
    before = variant base true row;
    after = variant trees.${row.tree} false row;
  };
  built = lib.filter (r: r.mode == "build") rows;
in
{
  builds = lib.concatMap (r: [
    (pair r).before
    (pair r).after
  ]) built;
  info = lib.listToAttrs (
    map (
      r:
      lib.nameValuePair r.label {
        inherit (r) attr tree mode find;
        before = (pair r).before.drvPath;
        after = (pair r).after.drvPath;
      }
    ) rows
  );
}
