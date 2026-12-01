# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# drvPath of every output of every system, or ERR where evaluation fails
let
  f = builtins.getFlake (builtins.getEnv "TREE");
  g =
    d:
    let
      r = builtins.tryEval d.drvPath;
    in
    if r.success then r.value else "ERR";
  names =
    set:
    let
      r = builtins.tryEval (builtins.attrNames set);
    in
    if r.success then r.value else [ ];
  kind =
    k:
    builtins.mapAttrs (
      s: v:
      if v ? drvPath then
        { "" = g v; }
      else
        builtins.listToAttrs (
          map (n: {
            name = n;
            value = g v.${n};
          }) (names v)
        )
    ) f.${k};
in
builtins.listToAttrs (
  map (k: {
    name = k;
    value = kind k;
  }) [ "packages" "devShells" "checks" "formatter" ]
)
