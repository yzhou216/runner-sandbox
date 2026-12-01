# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    { config, riscv64, ... }:
    {
      packages = {
        default = config.packages.rvsum;
        rvsum = riscv64.callPackage ./rvsum.nix { };
      };
    };
}
