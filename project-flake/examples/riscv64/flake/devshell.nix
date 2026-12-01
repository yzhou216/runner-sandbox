# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

{
  perSystem =
    {
      config,
      pkgs,
      riscv64,
      ...
    }:
    {
      # Shell in which make builds rvsum with the compiler for riscv64, and
      # make check RUN=qemu-riscv64 runs it on other systems
      devShells.default = riscv64.mkShell {
        inputsFrom = [ config.packages.rvsum ];

        packages = with pkgs; [
          qemu-user
          reuse
        ];
      };
    };
}
