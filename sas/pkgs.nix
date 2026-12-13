# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Nixpkgs with every package allowed, so that evaluation reaches as many
# derivations as possible on every system.
{
  nixpkgs,
  system,
}:
import nixpkgs {
  inherit system;
  overlays = [ ];
  config = {
    allowAliases = false;
    allowBroken = true;
    allowUnfree = true;
    allowUnsupportedSystem = true;
    allowInsecurePredicate = _: true;
    allowDeprecatedx86_64Darwin = true;
  };
}
