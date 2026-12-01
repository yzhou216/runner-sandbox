# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    { lib, pkgs, ... }:
    {
      _module.args = {
        crate = (lib.importTOML ../Cargo.toml).package;
        # Rustfmt with the unstable settings of rustfmt.toml turned on
        rustfmt = pkgs.rustfmt.override { asNightly = true; };
      };
    };
}
