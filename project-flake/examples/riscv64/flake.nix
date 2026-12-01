# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  description = "Sum of integers, added by RISC-V instructions";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        ./flake/common.nix
        ./flake/package.nix
        ./flake/devshell.nix
        ./flake/checks.nix
      ];
      # Systems that cross-build rvsum, and the one that builds it natively
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "riscv64-linux"
      ];
    };
}
