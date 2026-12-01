# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    {
      config,
      pkgs,
      rustfmt,
      ...
    }:
    {
      devShells.default = pkgs.mkShell {
        inputsFrom = [ config.packages.greet ];

        packages = [
          rustfmt
        ]
        ++ (with pkgs; [
          clippy
          reuse
          rust-analyzer
        ]);
      };
    };
}
