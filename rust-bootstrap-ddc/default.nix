# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

# rustc 1.92.0 of rustBootstrapChain built twice: with the chain's 1.91.1,
# which mrustc-bootstrap built (rust_1_92_chain), and with upstream's binary
# 1.91.1 (rust_1_92_binary, as in rust-bootstrap-probe/probe.nix).
{ nixpkgs }:

{
  rust_1_92_chain = (import nixpkgs { }).rustBootstrapChain.rust_1_92;
  rust_1_92_binary = import ../rust-bootstrap-probe/probe.nix {
    inherit nixpkgs;
    attr = "rust_1_92";
  };
}
