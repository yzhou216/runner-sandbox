# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# Lists the store outputs to compare between two Nixpkgs revisions: the
# outputs of the final stdenv, and the same kinds of outputs from the stages
# of the bootstrap that lead to them.  The result maps a label to
# { drv, output, path }, one entry per output of each package (`manifest`),
# and the packages themselves (`drvs`), for nix-instantiate.
{
  nixpkgs,
  system ? "aarch64-linux",
}:
let
  pkgs = import nixpkgs { localSystem = system; };
  inherit (pkgs) lib;

  # pkgs, then the package set of each earlier stage of the stdenv
  chain =
    p: n:
    if n == 0 || !(p ? stdenv) then
      [ ]
    else
      [ p ] ++ lib.optionals (p.stdenv ? __bootPackages) (chain p.stdenv.__bootPackages (n - 1));
  stages = chain pkgs 8;
  # Index in the chain: 0 final, 1 final no-op, 2 stage4, 3 stage3, 4 stage2,
  # 5 xgcc, 6 stage1
  stage = n: builtins.elemAt stages n;

  final = {
    "final/stdenv.cc.cc" = pkgs.stdenv.cc.cc;
    "final/stdenv.cc.libc" = pkgs.stdenv.cc.libc;
    "final/stdenv.cc.bintools.bintools" = pkgs.stdenv.cc.bintools.bintools;
    "final/gcc-unwrapped" = pkgs.gcc-unwrapped;
    "final/bash" = pkgs.bash;
    "final/bashNonInteractive" = pkgs.bashNonInteractive;
    "final/coreutils" = pkgs.coreutils;
    "final/gnused" = pkgs.gnused;
    "final/gnugrep" = pkgs.gnugrep;
    "final/gawk" = pkgs.gawk;
    "final/gnumake" = pkgs.gnumake;
    "final/gnutar" = pkgs.gnutar;
    "final/xz" = pkgs.xz;
    "final/zlib" = pkgs.zlib;
    "final/gmp" = pkgs.gmp;
    "final/hello" = pkgs.hello;
  };

  ladder = {
    "xgcc/gcc-unwrapped" = (stage 5).gcc-unwrapped;
    "stage1/binutils-unwrapped" = (stage 6).binutils-unwrapped;
    "stage1/patchelf" = (stage 6).patchelf;
    "xgcc/binutils-unwrapped" = (stage 5).binutils-unwrapped;
    "stage2/glibc" = (stage 4).glibc;
    "stage2/binutils-unwrapped" = (stage 4).binutils-unwrapped;
    "stage3/gcc-unwrapped" = (stage 3).gcc-unwrapped;
    "stage4/gcc-unwrapped" = (stage 2).gcc-unwrapped;
    "stage4/binutils-unwrapped" = (stage 2).binutils-unwrapped;
    "stage4/coreutils" = (stage 2).coreutils;
  };

  entries = lib.mapAttrs (_: d: d) (final // ladder);
  perOutput = label: d: map (o: {
    name = "${label}#${o}";
    value = {
      drv = d.drvPath;
      output = o;
      path = d.${o}.outPath;
    };
  }) d.outputs;
in
{
  manifest = builtins.listToAttrs (lib.concatLists (lib.mapAttrsToList perOutput entries));
  drvs = lib.attrValues entries;
}
