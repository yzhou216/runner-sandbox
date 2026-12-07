<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Drafts for upstream projects

Nothing here has been sent anywhere.

- `tinycc-riscv64-asm-immediate-operands.patch`: TinyCC's RISC-V assembler
  rejects an immediate as the second source operand of an R-type instruction,
  which GNU as takes for the I-type form.  musl 1.2.5 and later need it for
  `add sp,sp,-16` in `src/ldso/riscv64/tlsdesc.s`.  Nixpkgs applies the same
  change with `replace` in `tinycc/mes.nix` and `tinycc/musl.nix`.  Against
  TinyCC mob `cb41cbfe717e4c00d7bb70035cda5ee5f0ff9341`.
- `tinycc-riscv64-asm-sraw-sraiw-encoding.patch`: found while writing the
  above.  TinyCC assembles `sraw` as `srlw` and `sraiw` as `srliw`, since both
  lack funct7 `0100000`.  Nothing in the bootstrap chain assembles either, so
  Nixpkgs does not carry it.
- `tinycc-riscv64-asm-fcsr-pseudo-instructions.patch`: TinyCC takes `fscsr`
  and `fsrm` only with a destination register and does not know `fsflags`,
  while GNU as also takes `fscsr rs` for `csrrw zero, fcsr, rs`.  musl's
  `src/fenv/riscv64/fenv.S` has `fscsr t1`, which failed with "',' expected".
  Nixpkgs carries the `fscsr` and `fsrm` part with `replace`.  The encodings
  of all six forms match GNU as 2.46, and all twelve riscv64 assembly files of
  musl 1.2.6 assemble to the same instructions as with GNU as, apart from
  `li` sequences and relocations.  Against TinyCC mob `cb41cbfe`.
- `mes-malloc-brk-failure.patch`: Mes' `malloc` takes a failed `brk` for
  success, since Linux returns the old break rather than -1.  Under a QEMU
  that is not position independent, the guest heap meets QEMU at 0x400000,
  and tinycc-boot0 crashed on `lib/libc.c` instead of failing cleanly.  The
  sandbox now uses a position independent QEMU, so Nixpkgs does not need the
  fix.  Against GNU Mes 0.27.1; master is unchanged.
- `tinycc-static-libc-after-libtcc1.patch`: in a static link, tcc searches
  libc.a before libtcc1.a, whose long double routines on riscv64 call
  `memcpy` and `memmove`.  A program that calls only `strtold` failed to link,
  and gnulib's configure in coreutils then took `strtold` for missing and
  supplied its own, which clashed with musl's.  Nixpkgs carries it as
  `tinycc/libc-after-libtcc1.patch` for tinycc-musl.  Against TinyCC mob
  `cb41cbfe`; mob `79ba990` is unchanged.
