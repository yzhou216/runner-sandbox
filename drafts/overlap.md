<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Overlap of the aarch64 and riscv64 fork branches with Gskartwii's work

Read on 2026-12-09 from NixOS/nixpkgs #487398, #494106 and #569681, from
Codeberg `aleksi/mes` branches `aarch64` and `bugfixes`, and from the fork
branches `minimal-bootstrap-aarch64` (head 2490144f, 12 commits on ec17a778)
and `minimal-bootstrap-riscv64` (head a31a81a6, 28 commits on 09a32ca7) of
`yzhou216/nixpkgs`.

The Codeberg fork is 226 commits past its merge base 85ae9980 with upstream
Mes; the AArch64 port proper is the 8 commits 394a2972 to 63d88fa, preceded by
7 bugfix commits that are also on `bugfixes`.  The rest are DRAFT and XXX
experiments.  `bugfixes` is 10 commits past merge base c54282e9, of which 8
are the fixes below and 2 are the Mes 0.28 release commits.

## Per-commit table

| Branch | Commit | Relation | Reference and note |
| --- | --- | --- | --- |
| aarch64 | 4593e1f stage0-posix.mescc-tools: link with the word mode of hex2 on aarch64-linux | Overlaps | #487398 f5d3683e patches the same hex2 condition (`AARM64 || RISCV32`); here it is a separate hex2-word derivation instead of a sed of the fetched sources. |
| aarch64 | 94e5c43 minimal-bootstrap.mes: support aarch64-linux | Derives | Codeberg `aleksi/mes` `aarch64` (394a2972, 1a4d2fef, 78fc84c4) and `bugfixes` (81bf4a7c, 79615548, 83857a76, 0246129d, 6d863f4c, 8258f1b0, a3cb97cc).  #487398 25ec4048 fetches the same work as rev 7f613af0; this branch takes the release tarball and re-applies the port and the fixups. |
| aarch64 | 5c923bc minimal-bootstrap.tinycc-bootstrappable: support aarch64-linux | Derives | The AArch64 branch of `aleksi/tinycc-bootstrappable`; #487398 0fb52a4d does the same. |
| aarch64 | 99cb82f minimal-bootstrap.tinycc-mes: support aarch64-linux | Derives | The arm64 assembler branch of `aleksi/tinycc`; #487398 0fb52a4d does the same. |
| aarch64 | e553088 minimal-bootstrap.tinycc-musl: support aarch64-linux | Derives | Same `aleksi/tinycc` branch; #487398 d639e84b and 0fb52a4d. |
| aarch64 | 80d9b1e minimal-bootstrap.gcc46: rename to gcc4, use GCC 4.7 on aarch64-linux | Derives | #487398 73295443 makes the same rename and uses the same 4.7.4 AArch64 backport (9d2b63d).  Conflicts with #494106, which moves GCC into buildhosthost.nix and gcc/ng.nix. |
| aarch64 | ff5f84c minimal-bootstrap.linux-headers: use the architecture of the host | Overlaps | #487398 4a8cd13a and #494106 18ca5789 both use `hostPlatform.linuxArch`.  Conflicts with #494106 in the same file. |
| aarch64 | cc1252e minimal-bootstrap.gcc4-cxx: extract with GNU tar 1.35 on aarch64-linux | Overlaps | #487398 73295443 gives gcc4-cxx `gnutar-latest` for the same tar 1.12 ustar prefix bug.  Conflicts with #494106 default.nix. |
| aarch64 | 5d338efa minimal-bootstrap.gcc-glibc: use the dynamic linker of aarch64-linux | Overlaps | #487398 e8e7a3a3 uses the same `ld-linux-aarch64.so.1`.  #494106 1f0dd24d added `dynamicLinkerGlob` to master already; this commit sets it in default.nix.  Conflicts with #494106 default.nix. |
| aarch64 | 0587fb14 minimal-bootstrap: support aarch64-linux | Derives | One line, `supportedSystems`: #487398 default.nix adds the same.  Conflicts with #494106, which removes `supportedSystems`. |
| aarch64 | 8e9c38d8 stdenv: bootstrap aarch64-linux from minimal-bootstrap | Derives | One line in stage0.nix: #487398 878233c3 adds the same to `minbootSupportedSystems`.  Conflicts with #494106, which makes stage0 cross-compile from x86_64 by default. |
| aarch64 | 2490144f stdenv: drop the aarch64-linux bootstrap-files | Derives | #487398 878233c3 deletes the same two bootstrap-files and their default.nix entries.  #494106 drops bootstrap-tools from pkgs/stdenv/linux entirely, so it subsumes the deletion. |
| riscv64 | 1090d30 minimal-bootstrap.mes: support riscv64-linux | New | No counterpart; the riscv64 Mes sources were generated for this branch. |
| riscv64 | 69fe7aa minimal-bootstrap.tinycc-*: support riscv64-linux | New | Gskartwii's TinyCC work is AArch64; this is RISC-V support. |
| riscv64 | 3784f06 minimal-bootstrap.mes: initialize wait4 status in mes-m2 | New | Backport of upstream Mes ecbc87b8 (Andrius Stikonas). |
| riscv64 | 4028a32 minimal-bootstrap.tinycc-bootstrappable: unstable-2024-07-07 -> unstable-2026-11-04 | Overlaps | Follows janneke's mes-0.27, whose RISC-V zero-extension fix the branch README compares to `aleksi/mes` `bugfixes`; no code from him. |
| riscv64 | 6504bfb minimal-bootstrap.tinycc-{mes,musl}: accept immediate operands in RISC-V R-type instructions | New | RISC-V assembler fix. |
| riscv64 | 4769c0b minimal-bootstrap.gcc46{,-cxx}: support riscv64-linux | New | Ekaitz Zarraga's GCC 4.6 RISC-V backport.  Conflicts with #494106 GCC split. |
| riscv64 | b2fc648 minimal-bootstrap.tinycc-{mes,musl}: accept fscsr and fsrm without rd on RISC-V | New | RISC-V assembler fix. |
| riscv64 | 7bc4ef4 minimal-bootstrap.gnutar-{mes,musl}: give all unpacked files one mtime | New | RISE-specific unpack fix. |
| riscv64 | 34a6234 minimal-bootstrap.tinycc-musl: do not link shared objects statically | New | RISC-V linking fix. |
| riscv64 | beb0cbb minimal-bootstrap.gnused: unpack with gnutar-musl | New | RISE-specific unpack fix. |
| riscv64 | af818d9 minimal-bootstrap.tinycc-musl: search libc again after libtcc1 in static links | Overlaps | Same class of fix as the libc-after-libtcc1 part of `aleksi/tinycc` used by the aarch64 branch, written separately for RISC-V. |
| riscv64 | 0b4be7e minimal-bootstrap.linux-headers: build for the host architecture | Overlaps | #494106 18ca5789 and #487398 4a8cd13a; the commit message says so.  Conflicts with #494106 in the same file. |
| riscv64 | 02ccc7f minimal-bootstrap.gcc-glibc: find the dynamic linker on RISC-V | Overlaps | #494106 1f0dd24d `dynamicLinkerGlob`, already in master; this sets it in default.nix.  Conflicts with #494106 default.nix. |
| riscv64 | 4a8ec25 minimal-bootstrap.tinycc-{mes,musl}: link the return address in RISC-V call | New | RISC-V call pseudo-instruction fix. |
| riscv64 | ec8580b minimal-bootstrap.coreutils: keep src/false.c newer than src/true.c | New | Mes-tools workaround. |
| riscv64 | 2fc9837 stdenv: bootstrap riscv64-linux from minimal-bootstrap | Overlaps | Same stage0 and supportedSystems shape as #487398 878233c3.  Conflicts with #494106, which cross-compiles instead of building natively. |
| riscv64 | 2836ef8 minimal-bootstrap.gcc46{,-cxx}: empty STARTFILE_PREFIX_SPEC on riscv64 | New | Conflicts with #494106 GCC split. |
| riscv64 | 610d491 minimal-bootstrap.gcc46{,-cxx}: register EH frames from .init_array on riscv64 | New | Conflicts with #494106 GCC split. |
| riscv64 | 0bfa217 minimal-bootstrap.gcc46{,-cxx}: put EH tables into COMDAT groups on riscv64 | New | Conflicts with #494106 GCC split. |
| riscv64 | faaf0a3 minimal-bootstrap.mes: initialize the wait4 status only on riscv64 | New | Gating change only. |
| riscv64 | 8d32882 minimal-bootstrap.tinycc-*: apply the riscv64 changes only on riscv64 | New | Gating change only. |
| riscv64 | b8b2c65 minimal-bootstrap.{coreutils,gnutar,gnused}: restore mtimes this way only on riscv64 | New | Gating change; touches default.nix, so it conflicts with #494106. |
| riscv64 | 93ffdb7 minimal-bootstrap.gcc-glibc: name the dynamic linker of riscv64 | Overlaps | #494106 1f0dd24d; conflicts with #494106 default.nix. |
| riscv64 | bbaa470 minimal-bootstrap.linux-headers: keep ARCH=x86 on i686 and x86_64 | New | Gating change; overlaps the intent of #494106 18ca5789 and conflicts with it in the same file. |
| riscv64 | 9573d6f minimal-bootstrap.gcc46{,-cxx}: keep the build script of i686 and x86_64 | New | Gating change only. |
| riscv64 | e45d868 minimal-bootstrap.coreutils: set times with utimensat in touch on riscv64 | New | Mes-libc utime stub workaround. |
| riscv64 | 8473971 minimal-bootstrap.{gnumake-musl,gnused}: do not touch the unpacked tree on riscv64 | New | Follows from the working touch. |
| riscv64 | a31a81a minimal-bootstrap.tinycc-musl: say why shared-dynamic.patch is not for upstream | New | Comment only. |

## Commits that should credit Gskartwii

Identity in his Nixpkgs commits: `Aleksi Hannula <ahannula4+nixgit@gmail.com>`.
Identity in his Mes commits: `Aleksi Hannula <ahannula4@gmail.com>`.  Use the
Nixpkgs one in a `Co-authored-by` trailer on our Nixpkgs commits; do not
invent an address.

- 94e5c43: the Mes AArch64 port and the release fixups come from his `mes`
  `aarch64` and `bugfixes` branches.
- 5c923bc, 99cb82f, e553088: the tinycc-bootstrappable and TinyCC revisions
  are his branches.
- 80d9b1e: the gcc46 to gcc4 rename and the GCC 4.7 AArch64 backport are his
  change in #487398 73295443.
- 4593e1f: his hex2 patch in #487398 f5d3683e is the same sed.
- cc1252e and 5d338efa: his gcc4-cxx gnutar-latest and dynamic linker name.
- 0587fb14, 8e9c38d8, 2490144f: his stage0 line and bootstrap-files removal.
- 0b4be7e: his linux-headers host-arch change, as the commit message says.

The riscv64 commit 4028a32 follows janneke's mes-0.27, not Gskartwii's code,
so it should mention his `bugfixes` notes only if the user wants to.

## Open questions for the user

1. Does #494106 land first?  It cross-builds new systems from x86_64 by
   default, so adding aarch64 and riscv64 to `minbootSupportedSystems` after
   it would produce cross builds.  Is native-in-stage0 still wanted, or only
   as a follow-up after the cross path is merged?
2. Who owns #487398 now?  Should we rebase on his draft, take it over with his
   agreement, or keep our series separate and let him merge the Mes, TinyCC
   and GCC 4.7 pieces?
3. Should the riscv64 fixes go to him for `bugfixes`, or stay in a Nixpkgs PR
   that cites his notes?
4. One series for both architectures, or two PRs?  The linux-headers and
   gcc-glibc changes are duplicated in different forms and should be unified.
5. `Co-authored-by` on all nine commits above, or one credit commit, or an
   acknowledgements line in the PR body?
6. The unposted patches in `patches/` (Mes, mescc-tools, TinyCC) should be
   sent upstream.  Under whose name, and before or after the Nixpkgs PR?
7. Post the draft message on #569681, or contact him first on Codeberg?
