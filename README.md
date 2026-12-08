<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs minimal-bootstrap from hex0 on riscv64-linux, RISE and QEMU

This session builds the full-source bootstrap chain of Nixpkgs
(`pkgs/os-specific/linux/minimal-bootstrap`) for riscv64-linux from the fork
branch `minimal-bootstrap-riscv64` of yzhou216/nixpkgs, on to the stdenv, and
checks that the x86 chains still build with the same changes.

## Runners

- `ubuntu-24.04-riscv` (RISE): native riscv64 builds, the jobs `native-<n>`.
  RISE loses the jobs it runs every day at about 03:10 to 03:30 UTC.
- `ubuntu-24.04` with QEMU user emulation registered through binfmt_misc with
  the flag F: the jobs `qemu-<n>`.  QEMU is the dynamically linked, position
  independent `qemu-user` of nixos-unstable.  The static one is not position
  independent and sits at 0x400000, where the heap of a guest program linked
  at 0x10000 runs into it.
- `ubuntu-24.04` for the x86_64-linux and i686-linux regression builds.

## Layout

- `mb/milestones-riscv64.txt`: the milestones, one per line, as
  `<name>: <attribute>`, from mes to the stdenv and hello.
- `mb/gen-chain.sh`: writes a workflow that builds the milestones, one step
  each, in a chain of jobs.  Each job builds for at most 330 minutes and sets
  its output `state` to `more`, `done` or `failed`; the next job of the chain
  runs only on `more`.  A native job stops building by 02:50 UTC, and the
  next one waits in a `native-wait-<n>` job on an amd64 runner until 03:40,
  past the daily RISE outage.
- `mb/prune.sh`: drops from the file binary cache every path that the build
  closure of the milestones of the current revision does not produce.
- `mb/increment.sh`: after each milestone, adds the new store paths to the
  cache and packs the files that earlier artifacts lack.
- `mb/build.sh`, `mb/checkpoint.sh`, `mb/gen-workflow.sh`: the one-job
  workflows of the earlier runs.
- `mb/upstream/`: patches and drafts for upstream projects, not sent.

The cache travels as artifacts `nix-cache-<job>-<n>-<milestone>`.  The first
job of a chain downloads every `nix-cache-<job>*` artifact of the run that
`FROM_NATIVE` or `FROM_QEMU` names (as `RUN`, or `RUN:native` to start a QEMU
chain from the native cache), prunes it, and uploads the rest as
`nix-cache-<job>-1-base`, so that every run holds a complete cache.  Each job
also uploads its build logs as `logs-<job>-<n>`.

## Checking and resuming a chain

```sh
repo=yzhou216/runner-sandbox
gh run view <run> -R "$repo"
gh run download <run> -R "$repo" -n logs-native-1 -D logs
```

`logs-<job>-<n>` holds `build-<milestone>.log` for each milestone the job
reached, and `logs.tar` with the Nix build logs.  To continue a chain that
stopped, or to build a new Nixpkgs revision from its cache, write the
workflow again and push it:

```sh
rev=$(git -C <nixpkgs> rev-parse <commit>)
JOBS=native FROM_NATIVE=<run> SEGMENTS=8 bash mb/gen-chain.sh \
  .github/workflows/minimal-bootstrap-riscv64-native.yml \
  minimal-bootstrap-riscv64-native "$rev" mb/milestones-riscv64.txt
JOBS=qemu FROM_QEMU=<run>:native SEGMENTS=6 bash mb/gen-chain.sh \
  .github/workflows/minimal-bootstrap-riscv64-segments.yml \
  minimal-bootstrap-riscv64-segments "$rev" mb/milestones-riscv64.txt
nix run nixpkgs#actionlint
```

Each workflow runs only when a push changes its own file.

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
| 47835412222 | native | af818d9 | through tinycc-musl; musl-tools loops in the `sigsetjmp` check of bash 5.3's configure; cancelled |
| 47835412232 | qemu | af818d9 | the same |
| 47847602379 | x86_64, i686 | 02ccc7f | pass |
| 47868919070 | native | 4a8ec25 | mes-tools fails: coreutils 5.0 regenerates `src/false.c` with sed |
| 47868919070 | qemu | 4a8ec25 | through gcc46-cxx; gcc10 fails in the configure of `gcc/`: "cannot compute sizeof (long long)" |
| 47868957391 | x86_64, i686 | 4a8ec25 | cancelled, superseded |
| 47871649553 | native | ec8580b | through gcc46-cxx; cancelled in gcc10, superseded |
| 47871699888 | x86_64, i686 | ec8580b | pass |
| 47887103385 | native | 2fc9837 | through gcc46-cxx, from the cache of 47871649553; gcc10 fails as in 47868919070 |
| 47896647665 | native | 2836ef8 | cancelled, superseded |
| 47896647690 | qemu | 2836ef8 | cancelled, superseded |
| 47898118907 | native | 610d491 | through gcc46-cxx; gcc10 gets past configure, then fails to link `lto-wrapper`: `.gcc_except_table.*` of `libstdc++.a(locale_init.o)` refers to a discarded section |
| 47898118820 | qemu | 610d491 | through gcc46-cxx; cancelled in gcc10, superseded |
| 47923059199 | native | 0bfa217 | through gcc10 (53 min, so the COMDAT fix works), gcc-latest (3 h 10 min), static-tools (31 min) and glibc (1 h 32 min); gcc-glibc building since 05:58 on Dec 8; left running |
| 47923059146 | qemu | 0bfa217 | cancelled in gcc46-cxx, superseded by the native runs |
| 47936834358 | native (`-native2`) | 9573d6f | through tinycc-musl; musl-tools fails: gnutar-musl regenerates `getdate.c` and `doc/Makefile.in`, as `touch` of coreutils 5.0 changes no times (`utime` is a stub in mes-libc) |
| 47966333187 | native (`-native2`) | e45d868 | through tinycc-musl; musl-tools fails in gnumake-musl: with a working `touch`, its touches make `configure` newer than `doc/stamp-vti`, and make wants makeinfo |
| 47969271052 | native (`-native2`) | 8473971 | through musl, gcc46-cxx (32 min) and gcc10 (54 min); gcc-latest building since 05:19 on Dec 8; left running |

The x86_64-linux and i686-linux derivations of `minimal-bootstrap.test` are
the same at ec8580b, 2fc9837, 2836ef8, 610d491 and 0bfa217, so 47871699888
covers them all.

From 9573d6f on, the riscv64 changes apply only on riscv64, so the
x86_64-linux and i686-linux derivations of `stdenv`, `minimal-bootstrap.test`
and `hello` are the same as on master at the merge base 09a32ca, as
`nix-instantiate` shows.  The riscv64 derivations of mes,
tinycc-bootstrappable and tinycc-mes stayed the same, so the chain kept their
cache; the split of `static-link.patch` rebuilds tinycc-musl and what follows.
The workflow `minimal-bootstrap-riscv64-native2.yml` builds these revisions,
so that 47923059199 could carry on with 0bfa217.  The derivations are checked
again at the last fork head, a31a81a, against master at 09a32ca.

## Still running

When this session stopped (07:15 UTC on Dec 8), two chains were left
running unattended:

- 47923059199 (0bfa217, `minimal-bootstrap-riscv64-native.yml`): gcc-glibc,
  then `minimal-bootstrap.test`, the stdenv and hello.
- 47969271052 (8473971, `minimal-bootstrap-riscv64-native2.yml`):
  gcc-latest, then static-tools, glibc, gcc-glibc, `minimal-bootstrap.test`,
  the stdenv and hello.  8473971 has the same riscv64 derivations as the
  fork head a31a81a, which only changes a comment.

Check them with `gh run view <run> -R yzhou216/runner-sandbox`.  Each job
uploads `logs-native-<n>` when it ends.  To carry on after a chain stops,
regenerate `minimal-bootstrap-riscv64-native2.yml` with `FROM_NATIVE=<run>`
as shown above.  The riscv64 stdenv builds GCC 16.2.0 twice (`xgcc` and the
final `gcc`) with `--disable-bootstrap`, since `profiledCompiler` is set only
on x86, so each build should take about as long as gcc-latest and fit in one
job.

## Outcome

On riscv64-linux, the chain builds from hex0 natively on RISE through mes,
tinycc-mes, mes-tools, tinycc-musl, musl-tools (bash 5.3, coreutils 9.11,
gawk 5.4.1 and the rest), binutils, gcc46 with Ekaitz Zarraga's backport of
the RISC-V port, musl built with gcc46, and gcc46-cxx: at 2fc9837 in
47887103385 and at 610d491 in 47898118907.  QEMU user emulation reached the
same point at 4a8ec25 in 47868919070.

gcc10 failed natively first in the configure of `gcc/` (fixed at 2836ef8)
and then when linking `lto-wrapper` against `libstdc++.a` (fixed at
0bfa217).  At 0bfa217, 47923059199 built natively gcc10, gcc-latest (GCC
16.2.0), static-tools and glibc, the furthest milestone reached; gcc-glibc,
the test, the stdenv and hello were still building or queued when this
session stopped.  At 8473971, 47969271052 built natively through gcc10 and
was building gcc-latest.  So the stdenv and hello are not verified on
riscv64 yet.

The stdenv of riscv64-linux evaluates from minimal-bootstrap, without
bootstrap-tools, from 2fc9837 on.

x86_64-linux and i686-linux build `minimal-bootstrap.test`, the gcc-glibc
stage included, at ec8580b (47871699888), and their derivations are the same
at every later commit.

Fixes on the fork branch, each for the cause of a failure in these runs
unless it says otherwise:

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
- `minimal-bootstrap.gnused`: unpack with gnutar-musl, which keeps the
  times of the tarball.
- `minimal-bootstrap.coreutils`: set times with `utimensat` in `touch`
  (`coreutils/touch-utimensat.patch`).  `utime` is a stub in mes-libc, so
  `touch` changed no times and every touch in the chain did nothing; on RISE,
  gnutar-musl then regenerated `getdate.c` and `doc/Makefile.in`
  (47936834358).  The fix in Mes itself is the draft
  `mb/upstream/mes-utime.patch`.
- `minimal-bootstrap.{gnumake-musl,gnused}`: skip master's touches of the
  unpacked tree on riscv64.  gnutar-musl keeps the times of the tarball, and
  with a working `touch` the touches made `configure` newer than
  `doc/stamp-vti`, so make wanted makeinfo (47966333187).
- From 9573d6f on, every riscv64 change is gated on riscv64, with the
  linux-headers `ARCH` and the gcc-glibc `dynamicLinkerGlob` line in the
  form of the aarch64 branch `minimal-bootstrap-aarch64`, so the x86
  derivations are those of master.
- `minimal-bootstrap.tinycc-musl`: do not link shared objects statically, and
  search libc again after libtcc1 in static links.
- `minimal-bootstrap.linux-headers`: build for the host architecture, as
  Gskartwii's cross-compilation work does.
- `minimal-bootstrap.gcc-glibc`: find the RISC-V dynamic linker, as
  bintools-wrapper does.  Not reached in a run yet.
- `minimal-bootstrap.tinycc-{mes,musl}`: link the return address in the
  `call` pseudo-instruction.  tcc assembled it with a `jalr` that links
  nothing, so `call setjmp` in musl's `sigsetjmp` lost its return address,
  and bash 5.3's configure looped (47835412222, 47835412232).
- `minimal-bootstrap.coreutils`: write `src/false.c` again after unpacking,
  so that it is newer than `src/true.c` and make does not regenerate it with
  sed, which mes-tools lacks (47868919070).
- `minimal-bootstrap.gcc46{,-cxx}`: empty `STARTFILE_PREFIX_SPEC` on riscv64,
  as Nixpkgs' gcc does for current GCC.  It dropped the driver's own `lib`
  directory, so g++ did not find `libstdc++.a`, every C++ link test of gcc10's
  `gcc/configure` failed, and all type sizes came out as 0 (47868919070,
  47887103385).
- `minimal-bootstrap.gcc46{,-cxx}`: register the EH frames from `.init_array`
  on riscv64.  The port and musl leave `crti.o` and `crtn.o` empty, but GCC
  4.6 put the call of `frame_dummy` into `.init`, which nothing ran, so every
  C++ exception ended in `std::terminate`.  Found under qemu-riscv64 while
  checking the previous fix; checked under qemu-riscv64 with the gcc46-cxx
  that 47898118907 built natively.
- `minimal-bootstrap.gcc46{,-cxx}`: put the EH table of a function into its
  COMDAT group on riscv64, a backport of the GCC 4.8 change of 2012-08-07 to
  `switch_to_exception_section`.  On RISC-V the table refers to the code
  through relocations, since the assembler leaves label differences to the
  linker, so the table of a dropped duplicate inline function in
  `libstdc++.a` referred to a discarded section, and gcc10 failed to link
  (47898118907).  Reproduced with riscv64 binutils 2.46 and two objects
  holding the same COMDAT function.
- `stdenv`: bootstrap riscv64-linux from minimal-bootstrap
  (`minbootSupportedSystems` in `pkgs/stdenv/linux/stage0.nix`,
  `supportedSystems` in `minimal-bootstrap/default.nix`).  The stdenv of
  riscv64-linux then evaluates without bootstrap-tools.

Left for later:

- Follow 47923059199 and 47969271052 through gcc-glibc,
  `minimal-bootstrap.test`, the stdenv and hello, and fix what fails there
  on the fork branch, keeping the x86 derivations those of master.  hello
  also builds curl, openssl and krb5 for its `fetchurl`.
- Reconcile with the aarch64 branch, which also adds a system to
  `minbootSupportedSystems`, before a PR; coordinate with Gskartwii.
- A chain checkpoints only between derivations.  A derivation that needs
  more than the 330 minutes of one job starts again in every job of the
  chain and never finishes; gcc-latest or the GCC of the stdenv may need
  that on RISE, which then calls for a split build or a larger budget.
- Guix's gcc-boot-4.6.4 on riscv64 likely has the EH table problem too, but
  whether its later stages link C++ against its `libstdc++.a` is unchecked,
  so there is no draft for it.
- tinycc-mes has the same libc and libtcc1 order as tinycc-musl had; nothing
  in the chain has failed from it yet, and fixing it rebuilds everything from
  tinycc-mes.
- A cross-built tcc emits x87 long double constants; the chain builds tcc
  natively, so it does not meet this.
