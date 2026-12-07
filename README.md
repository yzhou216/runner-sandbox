<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs minimal-bootstrap from hex0 on riscv64-linux, RISE and QEMU

This session builds the full-source bootstrap chain of Nixpkgs
(`pkgs/os-specific/linux/minimal-bootstrap`) for riscv64-linux from the fork
branch `minimal-bootstrap-riscv64` of yzhou216/nixpkgs, and checks that the
x86 chains still build with the same changes.

## Runners

- `ubuntu-24.04-riscv` (RISE): native riscv64 builds, the job `native`.
- `ubuntu-24.04` with QEMU user emulation registered through binfmt_misc with
  the flag F: the job `qemu`.  QEMU is the dynamically linked, position
  independent `qemu-user` of nixos-unstable.  The static one is not position
  independent and sits at 0x400000, where the heap of a guest program linked
  at 0x10000 runs into it.
- `ubuntu-24.04` for the x86_64-linux and i686-linux regression builds.

## Layout

- `mb/build.sh`: builds attributes with a time budget and prints the end of
  each failed log.
- `mb/checkpoint.sh`: copies new store paths to a file binary cache, which
  each milestone uploads as the artifact `nix-cache-<job>`.
- `mb/gen-workflow.sh`, `mb/milestones-riscv64.txt`: generate the workflows
  with one step per milestone.  `FROM_NATIVE` and `FROM_QEMU` name a run whose
  cache a new run starts from.
- `mb/upstream/`: patches and drafts for upstream projects, not sent.

## Runs

Fork branch `minimal-bootstrap-riscv64` of yzhou216/nixpkgs.  "native" is a
RISE riscv64 runner, "qemu" is QEMU user emulation on ubuntu-24.04.

| Run | Job | Nixpkgs | Result |
| --- | --- | --- | --- |
| 47799564992 | native, qemu | 69fe7aa | cancelled, superseded |
| 47805291291 | native | 6504bfb | mes and tinycc-mes pass; tinycc-musl fails: musl's `fenv.S` has `fscsr t1` |
| 47805291291 | qemu | 6504bfb | tinycc-boot0 crashes in `lib/libc.c`: guest heap meets the static QEMU |
| 47807843323 | x86_64, i686 | 4769c0b | pass |
| 47816706623 | native, qemu | 4769c0b | workflow error: `BUDGET` unset in a step |
| 47818167589 | native, qemu | 4769c0b | cancelled, superseded |
| 47826027124 | native | b2fc648 | mes, tinycc-mes pass; mes-tools fails: gnutar regenerates `getdate.c` |
| 47826027124 | qemu | b2fc648 | same crash as in 47805291291 |
| 47827182307 | qemu (PIE QEMU) | b2fc648 | through tinycc-musl; musl-tools fails: gawk extensions, "fill_local_got_entries: huh?" |
| 47831530449 | native | 34a6234 | through tinycc-musl; musl-tools fails: gnused wants help2man |
| 47831530636 | qemu | 34a6234 | through tinycc-musl; musl-tools fails: coreutils, "strtold defined twice" |
| 47833110062 | x86_64, i686 | 34a6234 | cancelled, superseded |
| 47835412203 | x86_64, i686 | af818d9 | pass |
| 47835412222 | native | af818d9 | through tinycc-musl; still in musl-tools after 2 hours when this README was written |
| 47835412232 | qemu | af818d9 | through tinycc-musl; still in musl-tools after 2 hours when this README was written |
| 47847602379 | x86_64, i686 | 02ccc7f | pass |

## Outcome

On riscv64-linux, the chain builds from hex0 through mes, tinycc-mes,
mes-tools (gnumake, gnused, gnutar, gawk, bash 2.05b, coreutils 5.0, grep,
patch, gzip, heirloom), musl built with tcc, and tinycc-musl, natively on RISE
and under QEMU, at af818d9 in runs 47835412222 and 47835412232.

musl-tools (bash 5.3, coreutils 9.11, gawk 5.4.1 and the rest, built with
tinycc-musl) failed in earlier runs on gawk, gnused and coreutils, whose
causes af818d9 fixes.  Both runs were still building it after two hours when
this README was written, so whether it now passes is open.  binutils, gcc46
(with Ekaitz Zarraga's backport of the RISC-V port), musl, gcc46-cxx and gcc10
were not reached.

x86_64-linux and i686-linux build `minimal-bootstrap.test`, the gcc-glibc
stage included, with every change: runs 47835412203 (af818d9) and 47847602379
(02ccc7f) pass.

Fixes on the fork branch.  All but the last two fix the cause of a failure in
these runs; the last two are needed on riscv64 by reading, built on x86 only:

- `minimal-bootstrap.mes`, `minimal-bootstrap.tinycc-*`: riscv64 support.
  tinycc-bootstrappable follows janneke's mes-0.27 branch, which has a
  RISC-V zero-extension fix like the one in the `bugfixes` branch of
  Gskartwii (Codeberg aleksi), whose riscv64 notes guided this work.
- `minimal-bootstrap.mes`: initialize the `wait4` status in mes-m2, after
  Andrius Štikonas.
- `minimal-bootstrap.tinycc-{mes,musl}`: take immediates as the second
  source operand of R-type instructions, and `fscsr` and `fsrm` without a
  destination register, as GNU as does, for musl's riscv64 assembly.
- `minimal-bootstrap.gnutar-{mes,musl}`: give every unpacked file one mtime,
  since `untar` drops mtimes and the slow board regenerated `getdate.c`.
- `minimal-bootstrap.gnused`: unpack with gnutar-musl, since gnutar-mes
  cannot restore mtimes (`utime` is a stub in mes-libc).
- `minimal-bootstrap.tinycc-musl`: do not link shared objects statically, and
  search libc again after libtcc1 in static links.
- `minimal-bootstrap.linux-headers`: build for the host architecture, as
  Gskartwii's cross-compilation work does.
- `minimal-bootstrap.gcc-glibc`: find the RISC-V dynamic linker, as
  bintools-wrapper does.

Left for later:

- Build binutils through gcc-glibc on RISE.  gcc46 may need more than one
  6 hour job there, which needs a checkpoint inside the derivation.
- Add riscv64-linux to `supportedSystems` in `minimal-bootstrap/default.nix`
  and to `minbootSupportedSystems` in `pkgs/stdenv/linux/stage0.nix` once the
  whole chain builds, and build the stdenv from it.
- tinycc-mes has the same libc and libtcc1 order as tinycc-musl had; nothing
  in the chain has failed from it yet.
