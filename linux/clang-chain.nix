# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The attributes of freebsd/target.env with the chain's scope on clangStdenv,
# so that on GNU/Linux too the chain's C compiler and preprocessor is clang,
# as on FreeBSD.  Hugs and MicroHs come from the default stdenv.
#   nix-build linux/clang-chain.nix --arg nixpkgs /path/to/nixpkgs
{ nixpkgs }:
with import nixpkgs { };
let
  chain =
    (callPackage "${nixpkgs}/pkgs/development/compilers/ghc/bootstrap" {
      inherit (haskell.compiler) microhs;
    }).overrideScope
      (final: prev: { stdenv = clangStdenv; });
in
[
  chain.ghc622
  chain.ghc622.tests.fixpoint
  chain.ghc622.tests.hello
  chain.ghc622.tests.fork
  chain.ghc622.tests.compact
]
