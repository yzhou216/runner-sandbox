<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Upstream patch series for Mes, TinyCC and mescc-tools, tested against current heads

Session branch `minimal-bootstrap/2026-12-09-upstream-patches`.  Turns the
fixes found while porting the Nixpkgs minimal-bootstrap to aarch64-linux
and riscv64-linux into patch series for the upstream projects, rebased
onto their current heads, with before and after test runs.  Nothing was
sent; the user reviews and sends.

## Layout

- `patches/mes/` (4), `patches/tinycc/` (6), `patches/mescc-tools/` (1):
  `git format-patch` output against Mes 746a8209, TinyCC mob 79ba9908 and
  mescc-tools e87ce28 (M2libc c5dd5ec).
- `patches/mes-wip-aarch64/` (4): the Mes series rebased onto Aleksi
  Hannula's wip-aarch64 branch (dc0fcdb4).  `patches/tinycc-aleksi/` (1):
  the NOP padding patch for his tinycc branch only (mob has it already).
- `drafts/mes.md`, `drafts/tinycc.md`, `drafts/mescc-tools.md`: route,
  cover letter, test results and credits per project.
- `drafts/mes-bump-assessment.md`: what bumping Mes and
  tinycc-bootstrappable in Nixpkgs would drop and cost.
- `ci/` and `.github/workflows/upstream-*.yml`: the checks.  Pins in
  `ci/pins.env`.

## Outcome

| project | fix | still needed | test result | file |
|---|---|---|---|---|
| Mes | release the switch register | yes | amd64 `make check` exit 0 both variants (522 and 526 PASS, 0 FAIL); riscv64 three suites of four pass, the fourth cut by the 6 h limit; no aarch64 `make check` possible | patches/mes/0001 |
| Mes | stat and lstat flags swapped | yes (aarch64, riscv64 only) | new test passes on amd64 (not discriminating) and in the riscv64 gcc-lib suite; the base-vs-fix run is still going, see Runs | patches/mes/0002 |
| Mes | wchar_t from the compiler | yes | amd64 and riscv64 suites pass | patches/mes/0003 |
| Mes | utime with utimensat | yes | new test passes on amd64 and in the riscv64 gcc-lib suite; base-vs-fix run still going | patches/mes/0004 |
| mescc-tools | hex2 word mode for AArch64 | yes | aarch64 word program SIGILL before, exit 42 after; `make test` exit 0 on amd64 and aarch64, exit 2 on riscv64 in both variants (Kaem tests) | patches/mescc-tools/0001 |
| TinyCC | libc again after libtcc1 | yes | arm64 and riscv64: fake-libc link FAIL before, PASS after; `make test` exit 0 | patches/tinycc/0001 |
| TinyCC | arm64 wchar_t unsigned int | yes | arm64 musl headers check FAIL before, PASS after; tests2/159 | patches/tinycc/0002 |
| TinyCC | riscv64 call links ra | yes | riscv64 FAIL before, PASS after; tests2/160 | patches/tinycc/0003 |
| TinyCC | riscv64 sraw and sraiw | yes | encodings vs GNU as FAIL before, PASS after | patches/tinycc/0004 |
| TinyCC | riscv64 R-type immediates | yes | musl tlsdesc.s FAIL before, PASS after | patches/tinycc/0005 |
| TinyCC | riscv64 fscsr family | yes | musl fenv.S FAIL before, PASS after | patches/tinycc/0006 |
| TinyCC | arm64 NOP padding | no (in mob, `gen_fill_nops`); only for Aleksi's branch | arm64 check PASS on mob | patches/tinycc-aleksi/0001 |

Skipped, not upstreamable (patches against ancient Nixpkgs-only sources:
coreutils 5.0, gcc 4.6, tar 1.12 and similar): the
EH-frame, COMDAT, startfile and dynamic linker changes of gcc4, the
touch and mtime changes of coreutils and tar, the mes-malloc-brk
variant (not needed), and the Guix gcc-boot init-array change (untested).
Already upstream: arm64 NOP padding (mob `gen_fill_nops`), the wait4
status initialisation (Mes 0.27.2), strpbrk (0.28; Nixpkgs-side patch
only).

Runs: mescc-tools 48368582009; TinyCC 48437150495 (final checks; 48377045701
earlier); Mes amd64 and riscv64 48427532839 (riscv64 cancelled at the
6 h limit; amd64 base and patched complete); Mes aarch64 48435351533
(branch cannot build); Mes io tests on riscv64 48468008849 (still
running when this was written; the jobs `testsonly` and `patched` show
the three io tests against the old and the fixed libc files).

Notes:

- Job conclusions of `upstream-mes.yml` read "failure" for passing runs:
  the last command of `ci/mes.sh` is a grep without a match.  Read the
  MAKE-CHECK lines.  `ci/mes-aarch64.sh` and `ci/mes-io.sh` exit with the
  status of `make check`.
- MesCC needs nyacc 1.00.2 or 2.02.4: 3.00.0 lacks `c99-len-v` and the
  build stops at module/mescc/compile.scm, although INSTALL calls it
  known to work.
- The wip-aarch64 branch stops in its exit-42 scaffold test with
  "Target label ELF_sym is not valid", with or without the patches, so
  there is no `make check` for aarch64 Mes.
- Other agents' fork branches were checked for new upstreamable fixes
  (riscv64 stdenv, combined series, aarch64 branches): none besides the
  ones here; they carry Nixpkgs-side patches for old sources.
