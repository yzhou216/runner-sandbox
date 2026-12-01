# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    { config, pkgs, ... }:
    {
      # Shell in which make builds greet with the compiler of the package
      devShells.default = pkgs.mkShell {
        inputsFrom = [ config.packages.greet ];

        packages = [ pkgs.reuse ];
      };
    };
}
