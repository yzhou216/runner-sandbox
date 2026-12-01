# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    {
      config,
      pkgs,
      crate,
      ...
    }:
    {
      packages = {
        default = config.packages.greet;
        greet = pkgs.callPackage ./greet.nix { inherit crate; };
      };
    };
}
