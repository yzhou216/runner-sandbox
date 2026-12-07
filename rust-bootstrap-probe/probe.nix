# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# One toolchain of rustBootstrapChain built with upstream's binary of the
# release before it instead of the chain's toolchain, so that the recipe of
# every release can be tried at once, without waiting for the chain.
{ nixpkgs, attr }:

let
  pkgs = import nixpkgs { };
  platform = "x86_64-unknown-linux-gnu";
  before = {
    rust_1_92 = [ "1.91.1" "1c955c040dd087e4751d15588ddec288b4208bea16f8ec5046c164877e55fff7" ];
    rust_1_93 = [ "1.92.0" "6e5efd6c25953b2732d4e6b1842512536650c68cf72a8b99a0fc566012dd6ca5" ];
    rust_1_94 = [ "1.93.1" "fa99eb4e823fdeb8ee25e486c7973b4803013ac68c64e8f74880da788db9739c" ];
    rust_1_95 = [ "1.94.1" "ea7866c5cab0d8c99e7416bcc5f9ecf0e122d396b85c7e7dee5669f10ee80194" ];
    rust_1_96 = [ "1.95.0" "a47ac940abd12399d59ad15c877e7113fa35f2b9ec7e6a8a045d4fd8b9741dea" ];
    rust_1_97 = [ "1.96.1" "b177534946e6e5422d8a75398b39625c08eabad675c08bd3d6565d3ba90c8450" ];
    rust_1_98 = [ "1.97.1" "b4cdbc7cc6b0ee0a2666b1872769fdb2ad8393b28b63952f6493b4b400e4832b" ];
    rust_1_99 = [ "1.98.1" "24ba1338a2d35c5a3247936546429e163fa674d726102af18bdf624582c57aea" ];
    rust_1_100 = [ "1.99.1" "aded4e6c1d580415e7b594a3080d8e23e9cbe06f159f97e300aa6875211f71bf" ];
  };
  version = builtins.elemAt before.${attr} 0;
  binary = pkgs.callPackage (nixpkgs + "/pkgs/development/compilers/rust/binary.nix") {
    inherit version platform;
    src = pkgs.fetchurl {
      url = "https://static.rust-lang.org/dist/rust-${version}-${platform}.tar.gz";
      sha256 = builtins.elemAt before.${attr} 1;
    };
    versionType = "bootstrap";
  };
in
pkgs.rustBootstrapChain.${attr}.override {
  rustc = binary.rustc-unwrapped;
  inherit (binary) cargo;
}
