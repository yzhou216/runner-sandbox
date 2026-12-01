# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    { pkgs, ... }:
    {
      # Nixpkgs of riscv64 GNU/Linux, the one system that rvsum runs on, with
      # which the other systems cross-build it
      _module.args.riscv64 = if pkgs.stdenv.hostPlatform.isRiscV64 then pkgs else pkgs.pkgsCross.riscv64;
    };
}
