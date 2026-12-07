# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# The toolchains of rustBootstrapChain, and rustc 1.100.0 of Nixpkgs built
# twice: once with upstream's binary 1.100.0 (rustc_1_100_binary, the
# derivation of Nixpkgs master, which cache.nixos.org has) and once with the
# chain's 1.100.0 (rustc_1_100_source, the derivation of the branch).
{ nixpkgs }:

let
  pkgs = import nixpkgs { };
  chain = pkgs.rustBootstrapChain;
  inherit (pkgs.rust_1_100.packages.stable) rustc-unwrapped;
  platform = "x86_64-unknown-linux-gnu";
  binary = pkgs.callPackage (nixpkgs + "/pkgs/development/compilers/rust/binary.nix") {
    version = "1.100.0";
    inherit platform;
    src = pkgs.fetchurl {
      url = "https://static.rust-lang.org/dist/rust-1.100.0-${platform}.tar.gz";
      sha256 = "5fb0a7fff979867975f375e23687d265254ffc4129325351bb611c209519cd0b";
    };
    versionType = "bootstrap";
  };
in
chain
// {
  rustc_1_100_binary = rustc-unwrapped.override {
    inherit (binary) rustc cargo;
  };
  # cargo 1.100.0 of the branch, built with the chain's 1.100.0
  cargo_1_100_source = pkgs.rust_1_100.packages.stable.cargo;
  rustc_1_100_source = rustc-unwrapped.override {
    rustc = pkgs.wrapRustc chain.rust_1_100;
    cargo = chain.rust_1_100;
  };
}
