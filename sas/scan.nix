# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Reports structuredAttrs pitfalls in a slice of the attribute paths that
# list.nix wrote.  Only derivations with __structuredAttrs = true are checked.
# Each finding is one tab-separated line: path, class, attribute, detail.
#
#   C1      list element holding whitespace
#   Q       quote, dollar sign or backtick in an element of an argument list
#   C3      upper-case top-level attribute outside env, so not exported
#   C4      list attribute expanded as a scalar ($name) in a string attribute
#   NESTED  list attribute holding a list
#   FAIL    the path did not evaluate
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
  paths = lib.sublist from count (lib.importJSON pathsFile);

  # Attribute names whose values are argument lists
  flagish =
    n:
    builtins.match ".*([Ff]lags|FLAGS|[Aa]rgs|ARGS|[Oo]pts|OPTS|[Oo]ptions|[Pp]arams|[Pp]arameters|Array)" n
    != null;
  found = re: s: builtins.length (builtins.split re s) > 1;
  plain = builtins.unsafeDiscardStringContext;
  clean =
    s:
    let
      t = plain s;
    in
    builtins.replaceStrings [ "\n" "\t" ] [ "\\n" "\\t" ] (
      if builtins.stringLength t > 300 then builtins.substring 0 300 t + "..." else t
    );
  scalar =
    v: builtins.isString v || builtins.isInt v || builtins.isBool v || builtins.isFloat v || builtins.isPath v;

  check =
    a:
    let
      env = a.env or { };
      scripts = lib.mapAttrsToList (n: v: {
        inherit n;
        s = plain v;
      }) (lib.filterAttrs (_: builtins.isString) a);
      listFindings =
        n: v:
        let
          ss = map plain (builtins.filter builtins.isString v);
        in
        map (e: "C1\t${n}\t${clean e}") (builtins.filter (found "[[:space:]]") ss)
        ++ lib.optionals (flagish n) (
          map (e: "Q\t${n}\t${clean e}") (builtins.filter (found "[\"'$`]") ss)
        )
        ++ lib.optionals (builtins.length v > 1 || n == "outputs") (
          map (sc: "C4\t${n}\t${sc.n}") (
            builtins.filter (sc: found "\\$\\{?${n}([^A-Za-z0-9_[]|$)" sc.s) scripts
          )
        )
        ++ lib.optional (builtins.any builtins.isList v) "NESTED\t${n}\t";
      c3 = lib.concatMap (
        n:
        let
          v = a.${n};
        in
        lib.optional (
          builtins.match "[A-Z][A-Z0-9_]*" n != null && !(env ? ${n}) && (scalar v || builtins.isList v)
        ) "C3\t${n}\t${if builtins.isList v then "[list]" else clean (toString v)}"
      ) (builtins.attrNames a);
    in
    lib.concatLists (lib.mapAttrsToList listFindings (lib.filterAttrs (_: builtins.isList) a)) ++ c3;

  one =
    path:
    let
      p = lib.showAttrPath path;
      r = builtins.tryEval (
        let
          d = lib.attrByPath path null pkgs;
          a = if lib.isDerivation d then d.drvAttrs or { } else { };
          x = if a.__structuredAttrs or false then [ "SA\t\t" ] ++ check a else [ ];
        in
        builtins.deepSeq x x
      );
    in
    if r.success then map (l: "${p}\t${l}") r.value else [ "${p}\tFAIL\t\t" ];
in
lib.concatMap one paths
