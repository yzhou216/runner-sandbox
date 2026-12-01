# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem =
    {
      config,
      lib,
      pkgs,
      riscv64,
      ...
    }:
    let
      # qemu-riscv64 on systems other than RISC-V
      emulator = riscv64.stdenv.hostPlatform.emulator pkgs;
    in
    {
      checks = {
        reuse = pkgs.runCommandLocal "reuse-lint" { nativeBuildInputs = [ pkgs.reuse ]; } ''
          reuse --root ${../.} lint
          touch "$out"
        '';
        # Tests that the cross build cannot run itself
        tests = pkgs.runCommandLocal "rvsum-tests" { } ''
          sh ${../tests/run.sh} ${emulator} ${lib.getExe config.packages.rvsum}
          touch "$out"
        '';
      };

      treefmt = {
        projectRootFile = "flake.nix";
        programs = {
          nixfmt.enable = true;
          rumdl-format.enable = true;
          shfmt = {
            enable = true;
            indent_size = 0; # Tabs
          };
          taplo.enable = true;
          yamlfmt = {
            enable = true;
            settings.formatter.retain_line_breaks_single = true; # Blank line after the license
          };
        };
      };
    };
}
