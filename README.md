<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs D compilers bootstrapped from source through GDC 11 on x86_64-linux

Chain: `gdc-bootstrap` (GCC 11.5.0, C, C++ and D, built with GCC 15) builds
`gdc` (GCC 16.2.0 with D), whose `gdmd` builds a first LDC, which builds
`ldc`, which builds `dmd`.  Nixpkgs commits are on yzhou216/nixpkgs branch
`d-bootstrap-gdc` (tested head 30d824af5ad4); `d-bootstrap-gdc-squashed`
(d7b0529a19b5) holds the same tree as a clean series of 8 commits.
`d-bootstrap/target.env` names the tested commit.

Runner: ubuntu-24.04 with nothing-but-nix and install-nix-action.  One job
per attribute (`d-bootstrap-gdc-step.yml`); closures pass between jobs, and
between runs through `FROM`, as artifacts.

## State (2026-12-08 07:10 UTC, session stopped for other work)

At 30d824af5ad4, built in CI (runs 47966392799 and 47973077210): gdc-bootstrap,
gdc, gdmd, stage-1 LDC, ldc, dub, dtools, dmd with its checks (DMD test
suite, 3920 cases, and Phobos unit tests), `ldc.tests.no-references-to-compiler`,
hello programs for gdc-bootstrap, gdc, gdmd, ldc2 and dmd.  Default gcc,
stdenv, gcc13, gcc15, gfortran, gnat, libgccjit, gccgo, i686, cross, static
and LLVM stdenv drvs are identical to master (local `nix-instantiate`).

Still running unattended when the session stopped:

- 48005926214 (chain, a2cc46d): reuses every closure of 47973077210; ldc-compare
  and ldc-ddc with the fixed comparison already done (see below).  Its ldc-check and
  ldc-binary-check jobs re-run the plain Nixpkgs checkPhase and fail at
  `dshell/test6952.d` as before; ignore them.
- 48005926153 (ldc check, a2cc46d): the full LDC test suites of both builds
  with `d-bootstrap-check/default.nix`, then `compare`, which diffs the lists
  of failed tests.

## Runs

- 47929004174: gdc-bootstrap with the default stdenv (GCC 16) failed.
  GCC 11 does not build as C++20, the default of GCC 16
  (`libcody/cody.hh: no matching function for call to 'S2C(const char8_t [2])'`).
- 47931524359: gdc-bootstrap with GCC 13 and with GCC 15 both succeeded;
  cancelled during gdc for the switch to GCC 15.
- 47935485172: gdc-bootstrap and hello-gdc-bootstrap succeeded; gdc failed
  linking d21 (undefined `basic_string::_M_replace_cold`).  The C++ sources of
  GCC were compiled by the default g++ 16, which comes first on PATH as the
  build-platform compiler (`depsBuildBuild`), and linked by gdc 11 against
  libstdc++ 11.
- 47966392799 (5c82b6e8): everything succeeded (gdc 14 min, stage-1 LDC 8 min,
  ldc 5 min, dmd with checks 10 min) except ldc-check: the Phobos unit tests
  did not compile (`taking the address of stack-allocated local variable` in
  `@safe` code).  Nixpkgs passes `-DD_FLAGS=...`, which replaces the default
  runtime flags of LDC (`-w;-de;-preview=dip1000;-preview=dtorfields;-preview=fieldwise`);
  fixed in Nixpkgs by passing them as `D_EXTRA_FLAGS`.
- 47969015113 (dmd i686): `pkgsi686Linux.dmd` fails the same way at master
  18d85817 (rdmd) and at the branch (`dmd -run`): build.d, compiled by the
  2.090.1 bootstrap, is linked as a PIE with text relocations and segfaults.
  Broken on master already; the branch does not change the outcome.
- 47973077210 (30d824af): everything succeeded again, plus ldc-binary,
  ldc-stage3 and ldc-binary-stage3.  ldc-check and ldc-binary-check (plain
  checkPhase) both fail only at `dshell/test6952.d` in the debug DMD test
  suite (release suite passes for both).  ldc-compare and ldc-ddc failed
  because `runCommand` has no `ar`; their file lists are in the logs.
- 47976660716 (ldc check, b58d7d8): with test6952 fixed, ldc-binary-check
  passed both DMD test suites and ldc2-unittest, then failed 25 lit tests
  (PGO, XRay, fuzzer and MSan runtimes missing, dcompute); ldc-check failed
  `runnable/importc-test1.sh`, a race (see pitfalls), and stopped there.

## LDC comparison

LDC 1.42.0 from GDC and LDC 1.42.0 from the upstream 1.42.0 release, with
their own store paths replaced (run 47973077210, logs-ldc-compare): the
executables differ, as different compilers built them; the shared Phobos
libraries are identical; druntime and the static libraries differ in about a
dozen objects.  Most differences are a single SHF_GNU_RETAIN flag on a data
section (a ModuleInfo, vtable or ClassInfo), in both directions.  Cause:
LLVM's `TargetLoweringObjectFileELF::Used` (llvm 21.1.8,
TargetLoweringObjectFileImpl.cpp, `getModuleMetadata`) collects the
`llvm.used` globals of each module and is never cleared, and LDC compiles all
runtime modules in one process with one TargetMachine
(`COMPILE_ALL_D_FILES_AT_ONCE`), so a new global allocated at the address of
an earlier module's `__moduleRef` gets retained.  The output depends on the
heap layout of ldc2, not on the bootstrap.  A few objects (exception.o,
semaphore.o, switch_.o) also have one more or one fewer section.

Stage-3 diverse double-compiling (run 48005926214, logs-ldc-ddc): LDC built
by each of the two is not bit-identical either.  ldmd2 and the shared Phobos
libraries match; ldc2, the other tools and about 25 druntime objects differ,
most by one byte (retain flags), some by much more (gc.o 146 KB, io.o,
switch_.o, dwarf.o).  Not analysed further: the retain leak also hits the
compiler, whose D sources compile in one process too, and `--gc-sections`
then keeps different code.  Checking that needs LLVM with `Used` cleared per
module, or LDC built with its modules compiled separately.

## Pitfalls

- In a native build, stdenv's setup puts `depsBuildBuild` on PATH before
  stdenv.cc.  A GCC built with `overrideCC` therefore compiles with the
  default `g++` unless its build compiler is overridden too.
- GDC warns about the C-family options that cc-wrapper adds (`-idirafter`,
  fortify and format hardening), which breaks LDC's CMake, as it parses the
  stderr of the D compiler.
- libphobos links the bundled zlib, so the GCC builder must keep it for D.
- LDC's test suite has been off in Nixpkgs since 2020.  In the sandbox,
  `dshell/test6952.d` writes a `#!/usr/bin/env bash` script; the CMake setup
  hook exports `CTEST_PARALLEL_LEVEL`, so the release and debug DMD test
  suites run at once and race on `runnable/extra-files/importc_test.i` in the
  source tree.  `d-bootstrap-check/default.nix` fixes both for the sandbox
  only.
- `pkgs.runCommand` uses stdenvNoCC: no `ar` or `readelf` without binutils.
- A poll on 2026-12-08 returned 3.5 hours late (03:22 to 06:50 UTC); keep
  each poll short.

## LDC test suite results

- 48005926153 (a2cc46d): both builds fail the same 6 runtime-unittests
  (std.datetime.timezone x4, druntime-test-profile-debug/release) and the same
  25 lit tests; the dmd-testsuite and ldc2-unittest groups pass.  The diff of
  the lists is empty, so nothing comes from the GDC bootstrap.  Causes, all
  shared with master (Nixpkgs does not run the tests):
  - timezone: the tzdata setup hook exports `TZDIR` without a trailing slash
    and Phobos joins it with names it lists, giving `/Africa/Abidjan`.
  - profile: `druntime/test/profile/Makefile` sets `SHELL=/bin/bash`, absent
    in the build sandbox (Error 127).
  - 16 PGO, 2 XRay, 4 fuzzer, 2 MSan lit tests: Nixpkgs builds LDC without
    the compiler-rt libraries (configure warns about the compiler-rt
    directory).
  - dcompute_cl_addrspaces: lit runs `llc` from the dev output of LLVM.
- 48673970142 (272cef2): `d-bootstrap-check/default.nix` fixes the four causes
  for the check only; both jobs pass all 1876 ctest tests, the lit tests, the
  DMD test suite and the LDC unit tests (`compare` fails only because no test
  failed).

## Next steps

1. Done: 48673970142 is clean.
2. Move `d-bootstrap-gdc` to `d-bootstrap-gdc-squashed`
   (same tree; lease from `git rev-parse`), and consider sending the ldc
   `D_EXTRA_FLAGS` commit as its own PR.
3. Explain the stage-3 differences: rebuild both with LLVM patched to clear
   `Used` in `getModuleMetadata` (or `COMPILE_ALL_D_FILES_AT_ONCE=OFF` and
   separate compiler modules) and compare again.
4. Optionally report the LLVM `Used` set leak upstream (not posted).
