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
  of all six forms match GNU as 2.46.  The twelve riscv64 assembly files of
  musl 1.2.6 then assemble to the same instructions as with GNU as, apart from
  `li` sequences, relocations, and the `jalr` of `call`, which
  `tinycc-riscv64-asm-call-link-ra.patch` fixes.  Against TinyCC mob
  `cb41cbfe`.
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
- `tinycc-riscv64-asm-call-link-ra.patch`: TinyCC assembles the `call`
  pseudo-instruction as `auipc ra` and a `jalr` with `rd = zero`, so the call
  loses its return address.  musl's `src/signal/riscv64/sigsetjmp.s` has
  `call setjmp`; with it, `sigsetjmp` with a nonzero savemask followed by
  `siglongjmp` crashed, and the configure check of bash 5.3 for POSIX
  `sigsetjmp` looped until the job ran out of time (runs 47835412222 and
  47835412232).  Reproduced and checked under qemu-riscv64 with the
  tinycc-musl of run 47835412232.  Nixpkgs carries it with `replace` in
  `tinycc/mes.nix` and `tinycc/musl.nix`.  Against TinyCC mob `cb41cbfe`; mob
  `79ba990` is unchanged.
- `guix-gcc-boot-4.6.4-riscv64-init-array.patch`: for the GCC 4.6.4 RISC-V
  backport that Guix carries as `gcc-boot-4.6.4-riscv64-support.patch`.  Its
  `crti.S` and `crtn.S` are empty, as musl's are on riscv64, but GCC 4.6
  still put the call of `frame_dummy` into `.init`, which nothing runs, so
  every C++ exception ended in `std::terminate`.  Checked under qemu-riscv64
  with the gcc46-cxx of run 47887103385 and a `crtbegin.o` whose
  `frame_dummy` was called from `.init_array`.  Nixpkgs carries it as
  `gcc/riscv-init-array.patch`, next to `gcc/no-sys-dirs-riscv.patch`, which
  stays in Nixpkgs: Guix's `LIBRARY_PATH` hides the missing library
  directory there.  Against GCC 4.6.4 with the backport of Guix commit
  `5fc42861` applied.
- `mes-utime.patch`: `utime` in Mes' libc is a stub that returns success
  and changes nothing, so the `touch` of coreutils 5.0, built with it, changed
  no times.  The touches in the gnutar, gnused and gnumake builds that keep
  make from regenerating files then did nothing, and on the slow RISE runners
  gnutar-musl regenerated `lib/getdate.c` without yacc (run 47936834358).
  The draft implements `utime` with `utimensat` on Linux.  It is not built:
  Nixpkgs carries `coreutils/touch-utimensat.patch` instead, since a change to
  the sources of Mes would change the stdenv of i686-linux and x86_64-linux.
  Against GNU Mes 0.27.1; master still has the stub.
