# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    {
      lib,
      pkgs,
      system,
      ...
    }:
    let
      # greet for each system that Nixpkgs cross-builds it for
      builds = {
        x86_64-linux = pkgs.pkgsCross.gnu64.callPackage ./greet.nix { };
        aarch64-linux = pkgs.pkgsCross.aarch64-multiplatform.callPackage ./greet.nix { };
        riscv64-linux = pkgs.pkgsCross.riscv64.callPackage ./greet.nix { };
        x86_64-freebsd = pkgs.pkgsCross.x86_64-freebsd.callPackage ./greet.nix { };
      };
    in
    {
      # Builds for the other systems, from GNU/Linux, whose Nixpkgs
      # cross-builds for them all
      packages = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (removeAttrs builds [ system ]);
    };
}
