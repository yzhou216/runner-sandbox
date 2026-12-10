<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# TinyCC: link order, arm64 wchar_t, riscv64 assembler

Series: `patches/tinycc/0001` to `0006`, against mob 79ba9908 (still the
head of `mob` when this was written).  One commit per fix.  Never push to
`mob`; the series is for the mailing list.

| patch | subject |
|---|---|
| 0001 | tccelf: search libc again after libtcc1 in static links |
| 0002 | arm64: make wchar_t unsigned int on Linux (with tests2/159) |
| 0003 | riscv64-asm: link the return address in call (with tests2/160) |
| 0004 | riscv64-asm: fix the encodings of sraw and sraiw |
| 0005 | riscv64-asm: accept immediates in R-type instructions |
| 0006 | riscv64-asm: accept fscsr, fsrm and fsflags without rd |

Patches 0004 to 0006 extend the test added by 0003, so send 0003 first.

## Submission route

TinyCC has no pull request flow; the repository at repo.or.cz is
open-push and the project discusses patches on the tinycc-devel mailing
list (tinycc-devel@nongnu.org).  Suggested: send the series with
`git send-email` (or `git format-patch --cover-letter`) to that list,
the cover letter below as patch 0/6.  Do not push to `mob`.

The files `README`, `CodingStyle`, `Changelog` and `RELICENSING` of the
tree name no policy on contributions made with LLM assistance, so nothing
has to be disclosed; the user decides.  CodingStyle asks for C90, spaces
instead of tabs on modified lines and no unrelated reformatting; the
series follows it (checked: no added tabs, trailing blanks or `//`
comments).

Also in `patches/tinycc-aleksi/`: "arm64-asm: pad code to an alignment
with NOPs", written for Aleksi Hannula's tinycc-bootstrappable branch.
`mob` already pads with NOPs (`gen_fill_nops`), so it is not for the
mailing list.  It matters only to the tinycc-bootstrappable that the
Nixpkgs minimal-bootstrap uses; Aleksi's branch is at
codeberg.org/aleksi (check before sending anything there).

## Cover letter

Subject: [PATCH 0/6] arm64 wchar_t, static link order, riscv64 assembler fixes

These patches come from building the aarch64-linux and riscv64-linux
parts of the Nixpkgs full-source bootstrap (hex0 up to GCC) with tcc
0.9.28rc (mob).  Each fixes a bug that was found in that work.

1/6  In a static link, libc was searched before libtcc1 only.  libtcc1
     can need members of libc that the program does not: lib-arm64.c,
     which arm64 and riscv64 use for long double, calls memset, and tcc
     emits memcpy, memmove and memset calls for aggregates.  A program
     that calls strtold and nothing else that pulls in these members
     failed with "undefined symbol", which also made configure scripts
     take strtold for missing.  The patch searches libc again after
     libtcc1.

2/6  AAPCS64 makes wchar_t unsigned int, as GCC and musl do on arm64
     Linux.  tcc gave L'x' the type int and __WCHAR_TYPE__ was int, so
     WCHAR_MIN and WCHAR_MAX of musl, which depend on the sign of L'\0',
     disagreed with wchar_t, and the stdint.h check of gnulib failed.
     32-bit ARM Linux has the same unsigned wchar_t and may want the
     same change; I did not test it.

3/6  riscv64-asm emitted "call sym" as auipc and a jalr with rd = zero,
     so the return address was never saved.  GNU as writes rd = ra.
     musl's sigsetjmp.s uses call, and siglongjmp after sigsetjmp with a
     nonzero mask crashed.  The patch adds tests2/160, which assembles
     the GNU forms fixed here and in the next three patches.

4/6  sraw and sraiw lacked funct7 0100000 and were assembled as srlw and
     srliw.

5/6  GNU as takes an immediate as the second source of an R-type
     instruction and assembles the I-type form ("add sp,sp,-16" as
     addi).  musl 1.2.5 and later (src/ldso/riscv64/tlsdesc.s) rely on
     it.

6/6  GNU as takes "fscsr rs", "fsrm rs" and "fsflags rs"; tcc knew only
     the two-operand forms and not fsflags at all.  musl's fenv.S uses
     "fscsr t1".  The encodings match GNU as 2.46 for all six forms.

With 3/6 to 6/6, tcc assembles all 12 riscv64 assembly sources of musl
1.2.6 (src/*/riscv64/*.s, *.S); before, fenv.S and tlsdesc.s failed.

Tests: "make test" passes before and after on arm64 and riscv64.  The
new checks fail before and pass after; details below.

## Test results

Workflow `upstream-tinycc.yml` of the sandbox branch
minimal-bootstrap/2026-12-09-upstream-patches.  "base" is mob 79ba9908,
"patched" is the same with the six patches.  Debian musl 1.2.5 (musl-dev)
for the static links; musl 1.2.6 from the kraj/musl tag v1.2.6 for the
assembler check.

riscv64 (RISE runner ubuntu-24.04-riscv), run 48437150495:

| check | base | patched |
|---|---|---|
| make test | exit 0 | exit 0 |
| static link where only libtcc1 needs memset (fake libc, link only) | FAIL: unresolved reference to 'memset' | PASS |
| static strtold and frexpl links with the Debian musl | PASS | PASS (these do not discriminate: the start code of musl already pulls in memset) |
| assemble musl 1.2.6 riscv64 sources (12 files) | fenv.S and tlsdesc.s FAIL, 10 PASS | all 12 PASS |
| call links ra (disassembly of musl sigsetjmp.s as assembled by tcc has no "jalr zero,0(ra)") | FAIL | PASS |
| encodings of sraw, sraiw, R-type immediates and the fscsr family, compared with GNU as 2.42 (objdump) | FAIL | PASS |
| tests2/160_riscv_asm_gnu_forms | not in tree | PASS |

arm64 (GitHub runner ubuntu-24.04-arm), same run 48437150495:

| check | base | patched |
|---|---|---|
| make test | exit 0 | exit 0 |
| static link where only libtcc1 needs memset (fake libc, link only) | FAIL | PASS |
| static strtold and frexpl links with the Debian musl | PASS | PASS (not discriminating, as on riscv64) |
| musl headers: L'a' and L"a" have the type wchar_t, and WCHAR_MIN agrees with its sign (three _Static_assert) | FAIL | PASS |
| tests2/159_arm64_wchar (in-tree, added by patch 2/6) | not in tree | PASS (part of make test) |
| NOP padding in arm64 asm (already in mob) | PASS | PASS |

Run 48377045701 (head 84a502a, an earlier version of the same checks)
had `make test` exit 0 for both variants too.

## Credits

- The riscv64 assembler (riscv64-asm.c) is mainly by Ekaitz Zarraga and
  Danny Milosavljevic, the riscv64 code generator by Michael Matz, the
  arm64 code generator by Edmund Grimley Evans (names from the git
  history); the patches fix their code and follow it.
- Overlap with Aleksi Hannula's aarch64 branch of tinycc
  (codeberg.org/aleksi/tinycc, head 29ff4ffc): his commit "Remove libc
  dependency from lib-arm64" removes the memcpy and memmove calls of
  lib-arm64.c for the same symptom (long double code failing to link
  statically), but mob's lib-arm64.c still calls memset and tcc still
  emits such calls for aggregates elsewhere, so patch 1/6 is a general
  fix of the link order and complements his change.  His NOP padding is
  already in mob in another form.  Nothing in his tree changes wchar_t
  (tccdefs.h still defines it as int on arm64).
- Janneke Nieuwenhuizen's mes-0.28 branch of tinycc carries the other
  mes-related fixes (max_align_t, VLA, abort, PLT) and is not affected.
