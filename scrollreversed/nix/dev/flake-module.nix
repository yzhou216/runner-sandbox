# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: GPL-3.0-or-later

# Checks that need the inputs of ./flake.nix, added to those of the top-level
# flake in its dev partition
{ inputs, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        darwin-module = import ./darwin-module-check.nix {
          inherit lib pkgs;
          inherit (inputs) nix-darwin;
          module = inputs.self.darwinModules.default;
        };
      };
    };
}
