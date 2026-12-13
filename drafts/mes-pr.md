<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Target: codeberg.org/mes/mes, base branch wip-aarch64 (dc0fcdb4), from a fork branch holding patches/mes-wip-aarch64/.

Title: mescc and libc fixes found in the Nixpkgs aarch64 bootstrap

Body:

Four fixes, one commit each, rebased onto wip-aarch64 at dc0fcdb4.  They're the same patches I sent to bug-mes for master, see <https://lists.gnu.org/archive/html/bug-mes/2026-12/msg00006.html>.  The only conflict in the rebase was in module/mescc/compile.scm.

- mescc: Release the register of a switch expression.  The register that holds the value of a switch expression stayed allocated after the switch and into the next function, because fctn-defn->info doesn't reset the allocation.  With the four registers of aarch64, a few leaked registers spill every later expression to the stack, and the TinyCC built by MesCC misbehaved.
- lib: stat, lstat: Swap the flags of newfstatat.  Where only newfstatat exists (aarch64, riscv64), stat passed AT_SYMLINK_NOFOLLOW and lstat passed 0.  The coreutils 5.0 rm -f then left dangling symlinks in place and ln -s failed with EEXIST.  Adds lib/tests/io/90-lstat.c.
- include: sys/types.h: Use the wchar_t of the compiler.  wchar_t was always int, which conflicts with the stddef.h of a compiler whose wchar_t is unsigned int, such as GCC and TinyCC on aarch64.
- lib: utime: Implement with utimensat on Linux.  utime was a stub that returned success without changing anything, so the touch of coreutils 5.0 left file times alone.  Adds include/utime.h and lib/tests/io/90-utime.c.

Testing

wip-aarch64 doesn't get through `./configure && make` here, with or without these commits.  build.sh stops at the HEX2 step of the exit-42 test (earlier run: "Target label ELF_sym is not valid"), so there's no aarch64 `make check`.  The runs below use master (746a8209) plus the same four patches, nyacc 1.00.2 and Guile 3.0.

- amd64, `make check`: 522 PASS and 0 FAIL on master, 526 PASS and 0 FAIL with the patches (the two new tests run in two suites each).
- riscv64 (RISE runner), `make check`: the boot, mes and gcc-lib suites pass in both variants, and the two new tests pass in gcc-lib.  The mescc-lib suite was still running at the 6 h job limit with no failure so far.
- riscv64, io tests only: with the stat, lstat and utime files taken back from master, 90-lstat.c and 90-utime.c fail.  With the fixes they pass.
- The unfixed behaviour was found, and the fixes are exercised, by a native aarch64-linux bootstrap in Nixpkgs from hex0 up to GCC 16.2.0 on ubuntu-24.04-arm.

The runs are in <https://github.com/yzhou216/runner-sandbox>, branches minimal-bootstrap/2026-12-09-upstream-patches (runs 48427532839, 48468008849) and minimal-bootstrap/2026-12-12-aleksi-prs (run 49075390039).
