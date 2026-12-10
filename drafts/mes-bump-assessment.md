<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Bumping minimal-bootstrap Mes and tinycc-bootstrappable

Evaluation by reading only: no Nixpkgs change, no build of the bumped
chain.  Compared the 0.27.1 and 0.28 release tarballs (sha256
183a40ea... and 22d92e0b...), Mes master 746a8209, Aleksi Hannula's
`bugfixes` branch (3b549bb3, based on 0.28) and janneke's tinycc
`mes-0.28` branch (bb3a502).

## Mes 0.27.1 to 0.28

0.28 is a large change: a bytecode compiler and virtual machine replace
the evaluator (src/cc.c becomes src/compiler.c, src/m2.c and src/stack.c
are gone, stack and heap are allocated separately), and Mes needs
M2-Planet 1.13.1 or later.  The stage0-posix 1.9.1 of Nixpkgs pins
M2-Planet at exactly the Release_1.13.1 commit, so the bootstrap
tools need no bump.

Patches of pkgs/os-specific/linux/minimal-bootstrap/mes/default.nix:

| patch | 0.28 |
|---|---|
| _exit clobbers of rax and rdi (x86_64) | still needed, file unchanged |
| setjmp and longjmp in assembly (x86_64) | still needed, file unchanged |
| linkat: five arguments | still needed, file unchanged |
| SYS_nanosleep 0x33 (x86_64) | still needed, file unchanged |
| strpbrk returns NULL | fixed in 0.28; the two `replace` commands still match and give correct (partly dead) code, so they can be dropped without a rebuild risk |
| size_t to unsigned long in ntoab, ioctl3, lib.h | still needed, anchors match |
| has_l in vfprintf and vsnprintf | still needed, files unchanged |
| GUILE_LOAD_PATH, M1, HEX2, BLOOD_ELF, srcdest, MES_PREFIX | anchors still match (module/mescc/mescc.scm, src/mes.c, scripts/mescc.scm.in) |
| MES_ARENA, MES_STACK in src/gc.c | MES_ARENA matches; MES_STACK matches but 6000000 now trips `assert_msg (STACK_SIZE < (2 << 16))` in gc.c, so the value has to change |
| MES_MAX_ARENA in src/gc.c | the getenv is gone, the `replace` has no anchor |

So a plain bump to 0.28 drops one patch (strpbrk, harmless to keep),
keeps seven x86 fixes, and needs the gc.c replacements redone for
the new stack and arena handling.  It also needs sources.json
regenerated (gen-sources.sh; the lists change: src/compiler.c replaces
src/cc.c, m2.c and stack.c leave, a few libc entries move) and a check
of the hand-written config.h and the include/arch copies.  The
derivation uses the kaem.x86_64 script shipped in the tarball for
mes-m2, which is updated with the release.  Cost: moderate, and the
whole chain after Mes (tinycc-mes and everything built with it) rebuilds
and needs a test run; the x86_64-linux stdenv itself is not built from
minimal-bootstrap, so only minimal-bootstrap attributes and the riscv64
and aarch64 work depend on it.

Aleksi Hannula's `bugfixes` branch (0.28 plus eight commits, head
3b549bb3, 2026-10-31) carries fixes for all seven of the still-needed
x86 patches: x86_64 _exit clobbers, setjmp, linkat, nanosleep, printf
with non-long arguments, unsigned long over size_t, and the ABI
integer types.  None of it is in Mes master yet (the files are
identical to 0.28 there).  A bump to that branch would drop seven
Nixpkgs patches; it needs those commits upstream first, which is the
job of the coordination agent and Aleksi.

New patches a bump would need: none for x86 beyond the gc.c values
above.  The four patches of this series (switch register, stat and
lstat, wchar_t, utime) are needed on aarch64 and riscv64 only (stat and
lstat, utime) or change generated code on all architectures (switch
register), so on x86 they are optional; the switch register fix would
change x86 outputs.

## tinycc-bootstrappable

Nixpkgs uses janneke's tinycc at ea3900f6 (2024-07-07) and patches it
with six `replace` commands.  The `mes-0.28` branch (bb3a502) is nine
commits ahead of that revision, seven of them by Aleksi Hannula, and
contains the Nixpkgs workarounds:

| Nixpkgs patch | mes-0.28 branch |
|---|---|
| max_align_t in stddef.h | 8c325db stddef: Define max_align_t |
| VLA replaced by malloc in x86_64-gen.c | 06afb07 x86_64: Avoid use of VLA |
| abort() removed in x86_64-gen.c | 1c6a1bb x86_64: Avoid use of abort() |
| mescc bug in the shift of a conditional | d241c7a x86_64: Work around broken conditional expressions |
| relocate_plt in static links | ab11091 tccelf: Relocate PLT even if linking statically |
| static_link by default, libtcc1.c from mes-libc | not in the branch, stays in Nixpkgs |

The branch also has two fixes the Nixpkgs revision lacks (tccgen:
zero-extension, stdarg for RISC-V) and two build-script commits
(janneke's build.sh and cc.sh: "Remove -Dinline= kludge" and "Place
mescc output in mescc-tmp"), which change how tinycc-boot is built with
MesCC, so bootstrappable.nix has to follow them.  A bump drops five
of the six patches and the TODO comment in bootstrappable.nix ("may not
need following patches for mes 0.28").  Cost: moderate; tinycc-boot and
everything after rebuild.  The branch is janneke's, so the revision has
to be pinned by commit.

## Recommendation

Bump to 0.28 together with the tinycc mes-0.28 branch if the aim is to
leave 0.27.x: it removes the strpbrk patch (2 of the 35 `replace` commands of
the Mes derivation) and 5 of the 6 tinycc
`replace` commands, and the MES_STACK trap is fixed in the same change.  The larger win
(seven more Mes patches) waits for the bugfixes branch to reach master.
