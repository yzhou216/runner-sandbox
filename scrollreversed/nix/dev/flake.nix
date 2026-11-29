# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: GPL-3.0-or-later

# Inputs of the checks alone, which the partition of the top-level flake reads
# from here, so that they stay out of the lock files of the flakes that use it.
# Its outputs are unused.
{
  description = "Inputs of the checks of scrollreversed";

  inputs = {
    # Sources only, evaluated with the Nixpkgs of the top-level flake
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      flake = false;
    };
  };

  outputs = _: { };
}
