# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    {
      config,
      pkgs,
      system,
      ...
    }:
    {
      packages = {
        default = config.packages.greet;
        greet = pkgs.callPackage ./greet.nix { };
        # Named after the system that it runs on, as the builds for the others are
        ${system} = config.packages.greet;
      };
    };
}
