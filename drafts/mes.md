<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GNU Mes: switch register, stat and lstat, wchar_t, utime

Series: `patches/mes/0001` to `0004`, against Mes master 746a8209 (the
"Post-release update" after 0.28; the files these patches touch are
identical in the 0.28 release tarball).  One commit per fix, written as
ChangeLog entries as the manual asks.

| patch | subject |
|---|---|
| 0001 | mescc: Release the register of a switch expression. |
| 0002 | lib: stat, lstat: Swap the flags of newfstatat. (with test lib/tests/io/90-lstat.c) |
| 0003 | include: sys/types.h: Use the wchar_t of the compiler. |
| 0004 | lib: utime: Implement with utimensat on Linux. (with test lib/tests/io/90-utime.c) |

`patches/mes-wip-aarch64/` holds the same four patches rebased onto
Aleksi Hannula's wip-aarch64 branch (dc0fcdb4); the only conflict was in
module/mescc/compile.scm.  They are for Aleksi Hannula (Gskartwii) to take
(or not), not for the mailing list.

## Submission route

doc/mes.texi, node "Submitting Patches": patches produced by
`git format-patch`, sent to bug-mes@gnu.org, commit logs in ChangeLog
format.  Mes is a GNU package, so a contribution of more than a few
lines (patch 0004: two new files of about 35 lines each, mostly license header, and a test) may need the
FSF copyright assignment first; the manual does not say, ask the
maintainers (Janneke Nieuwenhuizen, Ekaitz Zarraga).  The repository
moved to codeberg.org/mes/mes; the manual and README still name only the
mailing list, so use that.

Nothing in the manual, README, HACKING or the Guix contribution pages
says anything about contributions made with LLM assistance; the user
decides about disclosure.

Style: the series follows the GNU style of the files it touches (checked
for tabs and trailing blanks).

## Cover letter

Subject: [PATCH 0/4] Mes C library and MesCC fixes for aarch64 and riscv64

These four patches come from a port of the Nixpkgs minimal-bootstrap
(hex0 up to GCC) to aarch64-linux and riscv64-linux.  Mes is the first
C compiler of that chain, and every defect below made a later stage
misbehave.  They apply to master and to the wip-aarch64 branch.

1/4  MesCC never releases the register that holds the value of a switch
     expression, so it stays allocated after the switch and into the
     next function.  With the four registers of aarch64, a few leaked
     registers spill every later expression to the stack, which made
     the TinyCC compiled by MesCC misbehave.  The patch restores the
     registers of before the switch after it.  The generated code of
     the other architectures changes too (fewer spills), which matters
     for anyone who compares bootstrap outputs.

2/4  Without the stat and lstat system calls (aarch64 and riscv64 have
     only newfstatat), stat passed AT_SYMLINK_NOFOLLOW and lstat passed
     0: the flags were swapped.  lstat followed symbolic links, and
     "rm -f" of the coreutils 5.0 of the bootstraps then left a
     dangling link in place and "ln -s" failed with EEXIST on it.  The
     patch adds a test with a dangling link.  It passes on amd64 where
     the system calls exist, and discriminates only on riscv64 (see the
     results).

3/4  sys/types.h defined wchar_t as int, which conflicts with the
     stddef.h of a compiler whose wchar_t differs, such as GCC and
     TinyCC on aarch64 (unsigned int).  The patch uses __WCHAR_TYPE__
     when it is defined.

4/4  utime was a stub that changed nothing and returned success, so
     programs built with the Mes C library, such as the touch of
     coreutils 5.0 in the bootstraps, took it for a working call.  The
     patch implements it with utimensat on Linux and adds a test.

Credits: Aleksi Hannula's AArch64 port and bugfixes branch
(codeberg.org/aleksi/mes) were the base of the aarch64 work; none of
the four fixes is in either branch.

## Test results

Workflows `upstream-mes.yml`, `upstream-mes-aarch64.yml` and
`upstream-mes-io.yml` of the sandbox branch
minimal-bootstrap/2026-12-09-upstream-patches.  nyacc 1.00.2 and
guile 3.0.  "base" is master 746a8209, "patched" the same plus the four
patches.

MesCC needs a nyacc that defines `c99-len-v` in (nyacc lang c99 parser):
nyacc 3.00.0, which INSTALL calls "known to work", does not define it,
and the build stops at module/mescc/compile.scm with "Unbound
variable: c99-len-v".  1.00.2 and 2.02.4 do.  Worth a note upstream.

amd64 (ubuntu-24.04), run 48427532839, `make check`:

| variant | exit | PASS | FAIL |
|---|---|---|---|
| base | 0 (999 s) | 522 | 0 |
| patched | 0 (1214 s) | 526 (the two new tests, in two suites each) | 0 |

The job status of that run reads "failure" although `make check`
exited 0: the last line of ci/mes.sh is a grep that finds nothing to
print.  Read the MAKE-CHECK lines.

riscv64 (RISE runner ubuntu-24.04-riscv), same run 48427532839.  `make
check` runs four suites; both jobs ran into the 6 h limit of the job
(cancelled at 05:10 UTC) in the fourth, so the result is the first
three suites complete and the fourth partial, in both variants:

| suite | base | patched |
|---|---|---|
| boot (Scheme scaffold) | 80 of 80 PASS | 80 of 80 PASS |
| mes (Mes tests) | 35 of 35 PASS | 35 of 35 PASS |
| gcc-lib (C library tests compiled by gcc, which is where stat and utime are used natively) | 213 tests: 211 PASS, 2 XFAIL, 0 FAIL | 215 tests: 213 PASS, 2 XFAIL, 0 FAIL (the new 90-lstat and 90-utime pass) |
| mescc-lib (compiled by MesCC) | cut at 70-stdarg, no FAIL so far | cut at 70-stdarg, no FAIL so far |

The new tests do not exist in base, so that table does not show that
they fail without the fixes.  The io run (workflow upstream-mes-io.yml,
run 48468008849) builds the patched tree, takes the three libc files of
the stat, lstat and utime fixes back from base ("testsonly") and runs
only the io tests.  That run was still going when this draft was written
(the riscv64 build of Mes alone takes well over an hour): read the jobs
"testsonly" and "patched" of run 48468008849 before sending.  Until then
the claim for patches 0002 and 0004 rests on the bug itself, found on
the aarch64 and riscv64 Nixpkgs chains (dangling links left by rm -f,
times not set by touch), and not on a measured base failure of the new
tests.

aarch64: the wip-aarch64 branch does not complete `./configure && make`
at dc0fcdb4, base or patched: build.sh stops at the exit-42 scaffold
test, "Target label ELF_sym is not valid", because
lib/linux/aarch64-mes/elf64-0header.hex2 references ELF_sym and
elf64-0exit-42.hex2 does not define it (run 48435351533, with the
patched hex2 of the mescc-tools draft).  That is independent of the
patches; the branch builds in the Nixpkgs chain through kaem.aarch64.
The aarch64 evidence for these fixes is therefore the Nixpkgs
minimal-bootstrap chain on aarch64-linux (fork branch
minimal-bootstrap-aarch64, 2490144f), where the unfixed behaviour was
found; there is no `make check` result for aarch64.
