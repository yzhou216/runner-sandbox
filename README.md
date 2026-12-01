<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# project-flake: examples of the skill on GNU/Linux, Darwin, and riscv64

The project-flake skill, which writes flake-parts flakes in the layout of
cinq and rv64_emu, ships three example projects.  `project-flake/examples`
holds a snapshot of them, and `project-flake/cross` holds the C example with
the `flake/cross.nix` snippet of the skill's `references/cross.md`.
`.github/workflows/project-flake-examples.yml` checks them.

## Runs

Run 46661500724 on 94ebe06, all twelve jobs passed:

- `examples/c` and `examples/rust` on `ubuntu-latest`, `ubuntu-24.04-arm`,
  and `macos-latest`: `nix flake check` (the build with `make check` or
  `cargo test`, `reuse lint`, and treefmt), `nix build` with
  `result/bin/greet Nix` printing `Hello, Nix!`, `nix fmt` changing nothing
  (11 and 14 files), and the dev shell (`make check`, or `cargo clippy`,
  `cargo test`, and the nightly `rustfmt --check`).
- `examples/riscv64` cross-built on `ubuntu-latest` and `ubuntu-24.04-arm`:
  `nix flake check` with the tests under `qemu-riscv64`, and the dev shell's
  `CC=riscv64-unknown-linux-gnu-gcc` building and testing with
  `make check RUN=qemu-riscv64`.  Both builds ran natively on RISE's
  `ubuntu-24.04-riscv` (`uname -m` printed `riscv64`), unpacked from their
  store closures, and passed `tests/run.sh`.
- The `cross.nix` snippet built `.#x86_64-linux`, `.#aarch64-linux`,
  `.#riscv64-linux`, and `.#x86_64-freebsd` on both GNU/Linux runners,
  aarch64 to x86_64-freebsd included.

The first push, b893194, started run 46661289692, which the second push
cancelled before it finished.
