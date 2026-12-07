# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The toolchains of rustBootstrapChain, and rustc 1.100.0 of Nixpkgs built
# twice: once with upstream's binary 1.100.0 (rustc_1_100_binary, as in
# Nixpkgs) and once with the chain's 1.100.0 (rustc_1_100_source).
{ nixpkgs }:

let
  pkgs = import nixpkgs { };
  chain = pkgs.rustBootstrapChain;
  inherit (pkgs.rust_1_100.packages.stable) rustc-unwrapped;
in
chain
// {
  rustc_1_100_binary = rustc-unwrapped;
  rustc_1_100_source = rustc-unwrapped.override {
    rustc = pkgs.wrapRustc chain.rust_1_100;
    cargo = chain.rust_1_100;
  };
}
