# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# What freebsd/build.sh builds from the Nixpkgs tree at $REV: the FreeBSD
# stdenv, GMP 6.1.2 with its old config.guess, and common autotools packages.
# automake and libtool install config.guess themselves, so their outputs show
# which shell its #! line names.
{ nixpkgs }:
let
  pkgs = import nixpkgs {
    system = "x86_64-freebsd";
    config = { };
    overlays = [ ];
  };
in
{
  inherit (pkgs)
    stdenv
    hello
    automake
    libtool
    expat
    libffi
    ;
  gmp612 = pkgs.callPackage ./gmp612.nix { };
}
