<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# rvsum

Sum of integers, added by RISC-V instructions, so that it runs on riscv64
GNU/Linux alone

`nix build` cross-builds `rvsum` on x86_64 and aarch64 GNU/Linux, and
`nix flake check` runs its tests under `qemu-riscv64`.  In `nix develop`,
`make check RUN=qemu-riscv64` does the same with the compiler for riscv64.

## License

Licensed under `0BSD OR CC0-1.0`
