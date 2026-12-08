<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GHC 6.2.2 bootstrap chain built natively on x86_64-freebsd in Nix 2.35's jail sandbox

The chain of nixpkgs#591060 (hugs, MicroHs, GHC 6.2.2) with its FreeBSD
port, yzhou216/nixpkgs `ghc-bootstrap-503150-freebsd` at ed369379, built
from Nixpkgs' FreeBSD bootstrap tools in FreeBSD virtual machines on
`ubuntu-24.04` runners.  Each job runs anyvm 0.7.7 directly (4 vCPUs, 14 GiB,
the Skylake-Client-v4 CPU model on Intel hosts) and builds for a set time,
then saves every store path as the artifact `nix-cache-<step>`; the next job
resumes from it (`.github/workflows/ghc-bootstrap-freebsd-sandboxed*.yml`,
`freebsd/build.sh`).  It continues the unsandboxed attempt of branch
`ghc-bootstrap/2026-12-07-freebsd`, whose builds saw the host's
`/usr/include` (run 47773996855, nixpkgs#547080).

## Status

As of 17:00 UTC on 2026-12-08, the whole chain builds natively on
x86_64-freebsd in Nix's jail sandbox, with the fixes below: every attribute
of `freebsd/target.env`, `haskell.compiler.ghc622Bootstrap` and its tests
`fixpoint`, `hello`, `fork` and `compact`, from Nixpkgs' FreeBSD bootstrap
tools up.  The FreeBSD stdenv took steps 1 and 2 of run 47847580445 (done at
21:01 UTC on 2026-12-07).  Run 48018367255 at 46791378 built Hugs, MicroHs
and cpphs, happy, GMP 6.1.2 with its tests, the configured GHC tree with its
generated sources, the runtime, stage 1, base (24 minutes), haskell98, stage
2 (2 hours 6 minutes for its C), stages 3 to 5 (3 minutes each), the boot
package database and `tests.fixpoint`, and failed in the installed compiler
(`inst.nix`) on `glafp-utils/lndir/lndir.c`, which clang rejects, as job
`clang` of run 48015432591 did on GNU/Linux.  Run 48055928591 at d4111423,
with lndir fixed, resumed from its cache and built the installed compiler
(15 minutes) and the three program tests, from 12:13 to 12:28 UTC.

On GNU/Linux the fixes keep the chain working: job `build` of run
48006867100 built every attribute with gcc at 750b4c7a, and a helper session
(run 48028508841, branch `ghc-bootstrap/2026-12-08-gcc-identical`) found
base and haskell98 byte for byte the same with gcc at ed369379 and 46791378.
At d4111423, the final commit, run 48055928243 built every attribute on
GNU/Linux both with gcc and with clang for the chain
(`linux/clang-chain.nix`).  A helper session (run 48028542210, branch
`ghc-bootstrap/2026-12-08-aarch64-check`) built every attribute on
aarch64-linux at 46791378; d4111423 adds `lndir-varargs.patch`, which
`inst.nix` applies there too, so aarch64-linux needs another check at
d4111423.

Stage 2's compiler is the first program of the chain with GHC 6.2.2's
runtime, and on FreeBSD that runtime stopped at once without 46791378, as
the megablock probe predicted (see Findings): stage3-hc of run 48015432541
failed with `getMBlocks: 1 megablock(s) at 0x28e8f9b00000 lie outside the
mblock map window at 0x500000000`.

The fixes are on yzhou216/nixpkgs branch
`ghc-bootstrap-503150-freebsd-fixes`, which is `ghc-bootstrap-503150-freebsd`
(ed369379) with one commit per problem:

- bc12dfb6 `hugs: fix the library build on FreeBSD`: base's own `execvpe` is
  renamed `__hscore_execvpe`, since FreeBSD 14.1's `unistd.h` declares
  `execvpe` with another type.  Also on branch `hugs-freebsd-execvpe` from
  master (9beb5db1).
- a7284466 `pass the build platform to GMP's configure`: GMP 6.1.2's
  `config.guess` runs `/usr/bin/uname` on FreeBSD, which the sandbox lacks,
  and probes the CPU.  On GNU/Linux the stdenv replaces `config.guess` with
  gnu-config's (`updateAutotoolsGnuConfigScriptsHook`); the FreeBSD stdenv
  has no such hook.
- 3f17aead `compile the constant generators as gnu89`: under C99 inline
  semantics, Stg.h's `extern inline` functions (`deRefStablePtr`, GMP's) get
  external definitions that need the runtime and GMP.  The chain linked the
  generators with unresolved symbols ignored, which GNU ld resolves to 0 and
  FreeBSD's `ld-elf.so.1` refuses.  With `-std=gnu89`, as the rest of the
  chain uses, no symbol is unresolved, and on GNU/Linux the generated
  headers are bit for bit the same as before.
- 426eab2d `haskell.compiler.microhs: find the path of mhs on FreeBSD`:
  MicroHs's `get_executable_path()` knew only Linux and macOS, so on FreeBSD
  `mhs` fell back to `argv[0]` and looked for its libraries next to the
  `bin/mhs` symlink.  The patch reads `AT_EXECPATH` with `elf_aux_info()`.
  Also on branch `microhs-freebsd-executable-path` from master (ff86ed9b).
- ee2a696b `fix GMP's t-sqrlo test under clang`: GMP 6.1.2's test reads
  uninitialised guard limbs, which GMP 6.3.0's test fills.  A clang 21 build
  of GMP 6.1.2 on GNU/Linux fails the test the same way, and passes it with
  the patch.
- b0e778c7 `raise the stack limit only to the hard limit`: `ulimit -s
  unlimited` fails for the build user on FreeBSD, whose hard limit is
  `kern.maxssiz` (512 MB); `ulimit -s hard` gives the most it may have.  On
  GNU/Linux, where a builder's hard limit is unlimited, nothing changes.
- bb87dab1 `run the C compiler as cc`: the chain's `base-order.py` runs `gcc
  -E` to order the modules of base, and its `config-hs.mk` names `gcc` as the
  stage compilers' C compiler and preprocessor (`cGCC`); the FreeBSD stdenv
  has clang and no `gcc`.  The patch to the pinned chain source
  (`applyPatches`) names `cc`, which every stdenv has.  3ab30e5c corrects
  the patch's description.
- 03291308 `preprocess Haskell source with clang as with GNU cpp`: GHC 6.2.2
  runs the C compiler's preprocessor in traditional mode on Haskell source,
  as C (`-x c`), and its sources rely on two ways in which GNU cpp differs
  from clang there.  clang takes a `#` after leading whitespace for a
  directive, so the closing `  #-}` of a `RULES` pragma stops it ("invalid
  preprocessing directive", base in run 47972579982), and it expands a
  function-like macro only when the `(` follows the name directly, so
  `ASSERT (e)` stays in the source.  The patch (`6.2.2/clang-cpp.patch`,
  applied by `tree.nix` and `inst.nix`) makes the driver preprocess Haskell
  source as `assembler-with-cpp`, as later GHCs do, and drops the space in
  the ten such macro calls of the modules this build compiles.  See
  Findings for how it was checked.
- 750b4c7a `keep the layout of Haskell source under clang`: after a macro
  call over several lines, or a line ending in a backslash, clang's cpp
  indents the next line by its column in bytes, so a line indented with tabs
  moves left, and stage 2 failed to parse UniqFM.lhs (run 47977791397).  The
  three lines of code this affects (UniqFM, Simplify, SetLevels) are now
  indented with spaces, to the same column.
- fe9619fe `apply the clang patch to the stage 2 source`: stages 2 to 5
  compile the pristine tarball (`stage2-src` in `stage2.nix`), not the
  patched tree that stage 1 compiles, so they missed `clang-cpp.patch`, and
  stage 2 failed on UniqFM.lhs again (run 48006867182, and job `clang` of
  48006867100).  `cpp/compare.sh` on the pristine sources with the patch
  and the chain's Ctype fixup gives the same result as on the tree.
- 46791378 `map the heap at its address on FreeBSD`: the runtime asks
  `mmap` for its heap at 0x500000000 (the chain's
  `rts/patches/0003-mblock-map-window.patch`), which FreeBSD takes only as a
  hint and moves (see Findings).  `6.2.2/rts-mmap-exact-freebsd.patch`,
  applied by `rts.nix` and `inst.nix` on FreeBSD, asks for the address
  itself with `MAP_FIXED | MAP_EXCL`, and for any address, as on Darwin, if
  something is mapped there already.  On GNU/Linux the derivations stay the
  same.
- d4111423 `give lndir's message functions prototypes`: GHC's copy of
  X11's `lndir.c` lacks the `Xfuncproto.h` that defines
  `NeedVarargsPrototypes`, so its `msg()` and `quit()` take `int` arguments
  in K&R style, and clang rejects the calls that pass them strings
  (`-Wint-conversion`, an error by default since clang 15; gcc accepts them
  under `-fpermissive`).  `6.2.2/lndir-varargs.patch`, applied by `inst.nix`,
  defines it as `Xfuncproto.h` does for an ANSI C compiler.

## Nix with the sandbox

FreeBSD's port has Nix 2.32, which has no FreeBSD sandbox.  Nix 2.35 added
the jail sandbox, on by default, and an x86_64-freebsd build to the
traditional installer, which Nix's Hydra cross-compiles from x86_64-linux
(flake job `hydraJobs.binaryTarballCross.x86_64-linux.x86_64-unknown-freebsd`).
Up to run 47830886556, `build.sh` installed the released
`nix-2.35.6-x86_64-freebsd.tar.xz`.  Since 834d167 it installs the same
tarball with the getmntinfo fix of NixOS/nix#16543 (see Findings):
`.github/workflows/ghc-bootstrap-freebsd-nix.yml` builds that job at tag
2.35.6 on an `ubuntu-24.04` runner, checks that the result is the released
tarball bit for bit, then applies `nix/getmntinfo-2.35.6.patch`, builds it
again, and uploads the tarball (run 47834856004, SHA-256
`ebcb7e212259219765ca48777aa9c5e5cc2bb2d98208429714429fda6b75f9f2`).  The
build steps download it as an artifact of that run (`NIX_RUN` in
`freebsd/target.env`) and check its SHA-256.  `build.sh` runs
`./install --daemon --no-channel-add --no-modify-profile`, which adds the
`nixbld` users and the rc.d service.  `nix.conf` gets `sandbox = true` and
`sandbox-fallback = false`, so a build that cannot get its jail fails instead
of running outside it.  Before the real build, `freebsd/sandbox-test.nix`
must find no `/usr/include`, `/usr/lib`, `/usr/local` or `/etc/rc.conf`, a
non-root build user, the host name `localhost`, `PWD=/build`, and no network.
It passed in every job:

```
sandbox test: uid 30001, host localhost, PWD /build, /bin/sh is 5.3.9(1)-release
```

## Runs

| Run | Release | Outcome |
| --- | --- | --- |
| 47799212935 | 15.1 | Step 1 (47 min): gnum4, gettext, bison and the other packages that failed unsandboxed now build.  libuv 1.53.0 fails `poll_nested_kqueue`, which blocks cmake and so LLVM.  Cancelled in step 2. |
| 47793594269 (earlier branch, 1cfd0f6) | 15.1 | The same installation, without the sandbox test.  Step 1 (277 min) built everything that does not need libuv (2330 paths); libuv failed `poll_nested_kqueue` the same way, and nothing else failed. |
| 47809345909, 47811884817 | 15.0, 15.1 | `upstream/kqueue-nonblock.c`: libuv's O_NONBLOCK sequence on a kqueue works on 15.0 and fails with ENOTTY on 15.1-RELEASE-p6.  The first run's expectation was wrong; the second passed. |
| 47809120349 | 15.0 | Step 1 (36 min), resumed from 47799212935: libuv passes its tests, and cmake, ninja and llvm-tblgen build.  Its cache kept 2061 of the 2349 paths in either cache (see below).  Cancelled before step 2. |
| 47816865904 | 15.0 | Resumed from both step 1 caches (2349 paths).  Step 1 (Intel Xeon 6975P-C host) built until its deadline, the last 40 minutes on the first `llvm-21.1.8`, and saved 2352 paths.  In step 2 the daemon died 0.14 s into the first substitutions from the cache ("Nix daemon disconnected unexpectedly"), before any build. |
| 47830886556 | 15.0 | Resumed from step 2 of 47816865904 with the same released Nix.  Step 1 (Intel Xeon 6975P-C host, 143 minutes of building) substituted its paths without a crash, built the first `llvm-21.1.8` in 100 minutes, then `lld`, `llvm-binutils` and `freebsd-boot-1-bintools`, and was 42 minutes into the first `clang-21.1.8` at the deadline; it saved 2368 paths.  dmesg lists 15 `opt` and 5 `IslTests` processes ended by SIGABRT in one jail, most likely LLVM's crash and death tests (`not --crash`, gtest death tests) in its check phase; the `llvm` build succeeded.  Cancelled in step 2 for the patched Nix. |
| 47834856004 | | `ghc-bootstrap-freebsd-nix.yml`: the flake job reproduced the released tarball and built the patched one. |
| 47837293839 | 15.0 | `ghc-bootstrap-freebsd-sandboxed-probe.yml`: one 40-minute step with the patched Nix, from the same cache as 47830886556.  On an Intel Xeon Platinum 8573C host, the patched Nix passed the sandbox test, substituted all 256 paths from the cache without a crash, and built the first `llvm-21.1.8` until the deadline.  The job then sat idle for 7 minutes: killing the resource log left its `sleep 600` holding ssh's output open (fixed in 65f48e6). |
| 47847580445 | 15.0 | The chain with the patched Nix, resuming from step 1 of 47830886556 (2368 paths).  Step 1 (16:07 to 18:38 UTC) and step 2 finished the stdenv: the first `llvm-21.1.8` again (about 85 minutes), `lld`, `clang-21.1.8` (50 minutes), `compiler-rt` and `stdenv-freebsd` at 21:01.  The chain then failed at once in three places: GMP 6.1.2's `config.guess` runs `/usr/bin/uname`; Hugs's `HsBase.h` declares `execvpe`, which FreeBSD's `unistd.h` declares differently since 14.1; and the configured tree's constant generators, linked with unresolved symbols ignored, did not start (`ld-elf.so.1: Undefined symbol "stable_ptr_table"`). |
| 47935805085 | 15.0 | At yzhou216/nixpkgs 3f17aead (fixes for those three), from step 2 of 47847580445.  Step 1 (14 minutes) built the patched Hugs, whose `executeFile` with an environment works (`hugs/exec-env.hs`), the configured tree and the patched GMP, which then failed its `t-sqrlo` test; and MicroHs, whose `mhs`, started through its `bin/mhs` symlink, found no Prelude. |
| 47967287635 | 15.0 | At ee2a696b (MicroHs and GMP test fixes), from step 1 of 47935805085.  Step 1 (20 minutes) built GMP 6.1.2 with its tests, MicroHs, cpphs, happy, genprimopcode, the GHC tree and runtime; stage 1 then failed on `ulimit -s unlimited` ("Operation not permitted"). |
| 47967651841 | 15.0 | `ghc-bootstrap-freebsd-stack.yml`: `kern.maxssiz` is 512 MB, the hard stack limit; `nobody` cannot run `ulimit -s unlimited` but can run `ulimit -s hard`, and root's `unlimited` is cut to 512 MB. |
| 47970184181 | 15.0 | At b0e778c7 (`ulimit -s hard`), from step 1 of 47967287635.  Step 1 built stage 1 (02:25 to 02:32 UTC); base then failed at once: `base-order.py` found no `gcc` (`FileNotFoundError`). |
| 47972579982 | 15.0 | At bb87dab1 (the C compiler as `cc`), from step 1 of 47970184181, with a 280-minute step 1.  Stage 1 was built again (its `cGCC` changed); base then failed at once on clang's preprocessing of `GHC/Base.lhs` ("invalid preprocessing directive" at each `  #-}`). |
| 47977791397 | 15.0 | At 03291308 (clang preprocessing Haskell as GNU cpp), from step 1 of 47972579982.  Stage 1 (8 minutes), base (23 minutes) and haskell98 (2 minutes) built; stage2-hc then failed to parse `utils/UniqFM.lhs` line 337, which clang's cpp had indented by its column in bytes. |
| 48006867182 | 15.0 | At 750b4c7a (the layout kept), from step 1 of 47977791397.  Stage 1, base and haskell98 built again (the tree changed); stage2-hc failed on `UniqFM.lhs` line 337 again, because stage 2 compiles the pristine tarball without the patch. |
| 48015432541 | 15.0 | At fe9619fe (the patch in the stage 2 source), from step 1 of 48006867182.  Started at 08:00 UTC on 2026-12-08.  Stage 2 built (its C in 2 hours 5 minutes); stage3-hc then failed at 10:16, when stage 2's compiler first ran: `getMBlocks: 1 megablock(s) at 0x28e8f9b00000 lie outside the mblock map window at 0x500000000`, as run 48015916143 predicted. |
| 48015916143 | 15.0 | `ghc-bootstrap-freebsd-mblock.yml`: `rts/mblock-probe.c` allocates 201 megablocks as the runtime does, 20 times as root and 20 times as `nobody`.  In every process 199 to 201 came back misaligned and 200 or 201 landed outside the window, from 0x823300000 to 0x3e69c8900000.  Failed, as it should with the runtime as it was. |
| 48017553397 | 15.0 | The same probe with the first address `mmap` returned, and a variant with `MAP_FIXED \| MAP_EXCL` (`-DEXACT`).  As the runtime was, the hint 0x500000000 came back as a random page from 0x820eff000 to 0x82350b000.  With the exact mapping, all 40 processes got their 201 megablocks at 0x500000000 to 0x51f100000, none misaligned or outside.  `procstat -v` puts the stack (0x800b8e000) and the shared libraries (0x822b77000 on) just above the C heap's 32 GB. |
| 48018367255 | 15.0 | `ghc-bootstrap-freebsd-sandboxed-b.yml` at 46791378 (the heap address), from step 1 of 48006867182.  Started at 08:18 UTC on 2026-12-08.  Run 48018367202, which the same push queued behind 48015432541 for the same commit, was cancelled.  Built the runtime, base, haskell98, stage 2 (08:50 to 10:56), stages 3 to 5, the boot package database and `tests.fixpoint` (passed at 11:11).  The installed compiler failed at 11:04 on `glafp-utils/lndir/lndir.c` (`-Wint-conversion` errors under clang 21), so `tests.hello`, `fork` and `compact` did not run. |
| 47935805082, 47967287530, 47968740620, 47972579838 | x86_64-linux | `ghc-bootstrap-linux-check.yml`: the same attributes at the fixed commits on GNU/Linux, whose derivations the fixes change too.  All four were cancelled for newer commits, after the patched Hugs passed `hugs/exec-env.hs`. |
| 47977791392 | x86_64-linux | At 03291308: job `build` (gcc) built all the attributes, the fixpoint, hello, fork and compact tests included, in 3 h 17 min.  Job `clang`, the same attributes with `clangStdenv` for the chain (`linux/clang-chain.nix`), failed in stage2-hc on `UniqFM.lhs` line 337 as FreeBSD did. |
| 48006867100 | x86_64-linux | At 750b4c7a: job `clang` failed on `UniqFM.lhs` as FreeBSD did; job `build` (gcc) built every attribute, the tests included, in 3 h 20 min. |
| 48015432591 | x86_64-linux | `ghc-bootstrap-linux-clang.yml`, the clang job on its own at the commit of `linux/clang.env`, so that it does not cancel the gcc job: fe9619fe.  Built every stage and the fixpoint check with clang; the installed compiler failed on `lndir.c` as on FreeBSD. |
| 48055928591 | 15.0 | At d4111423 (lndir's prototypes), from step 1 of 48018367255.  Started at 12:04 UTC on 2026-12-08.  Built the installed compiler (12:13 to 12:28) and `tests.hello`, `fork` and `compact`; with the paths of the cache, every attribute is built.  Success. |
| 48055928243 | x86_64-linux | At d4111423: jobs `build` (gcc) and `clang`.  Started at 12:04 UTC on 2026-12-08.  Both built every attribute, the tests included: `clang` by 15:03, `build` by 16:19. |

## Findings

- FreeBSD 15.1 cannot set O_NONBLOCK on a kqueue descriptor.  FreeBSD
  45fa340b10cd (D52721) sets the flag only when the file's `fo_ioctl`
  accepts FIONBIO, and `kqueue_ioctl()` rejects every command.  On 15.0 the
  flag was set anyway, so libuv's `uv_poll_init()` worked.  The fix belongs in
  the kernel; `upstream/` has the draft report, an untested patch, and a draft
  libuv issue.  The build uses 15.0, the release of Nixpkgs' FreeBSD package
  set (`release/15.0.0`).  Nixpkgs' libuv fails to build on 15.1 hosts until
  FreeBSD fixes this.
- Nix 2.35.6's daemon can crash on FreeBSD when it substitutes several paths
  at once.  `deletePath()` calls `getmntinfo()` to find the sandbox's nullfs
  mounts below the path, and FreeBSD's `getmntinfo()` returns a static
  buffer that it reallocates when the number of mounts changes, so threads
  calling it together can use freed memory.  NixOS/nix#16543 (open) puts a
  mutex around the call; `nix/getmntinfo-2.35.6.patch` is its backport to
  2.35.6, where the upstream commit does not apply.  The crash in step 2 of
  run 47816865904 came 0.14 s after five parallel substitutions started,
  while step 1 of run 47830886556, with the same Nix, cache and paths, got
  past them, as a race would.  No core dump was kept then, so the cause is
  inferred from where the daemon died and from #16543; `build.sh` now sets
  `kern.corefile` and prints a backtrace of every thread of each core dump.
  The race depends on timing, so the clean probe (run 47837293839) shows
  that the patched Nix works, not that the patch removes the crash.
- `nix copy --all` exports only the paths in the local store, so a step that
  resumes from a binary cache drops the paths no build of it fetched: run
  47809120349 resumed from 2278 paths and saved 2061, 288 short of both
  caches together.  `build.sh` now starts
  `cache-out` as a copy of `cache-in`, and the first job can merge several
  caches (`FROM` in `freebsd/target.env`).
- The deadline stops builds in progress, which restart from the beginning in
  the next step.  Step 1 of run 47816865904 spent its last 40 minutes on the
  first of the three `llvm-21.1.8` builds of the stdenv bootstrap, and step 1
  of run 47830886556 its last 42 minutes on the first `clang-21.1.8`.  Steps of
  280 minutes waste less.  Stopping new builds at a soft deadline and
  letting running ones finish before the job's limit would waste less still,
  but `nix-build` has no such option, so `build.sh` stops everything.
- The FreeBSD stdenv (`pkgs/stdenv/freebsd`) does not put
  `updateAutotoolsGnuConfigScriptsHook` among its default build inputs, as
  the GNU/Linux and Darwin stdenvs do, so every autotools package runs its own
  `config.guess`.  Old ones run `/usr/bin/uname`, which the sandbox lacks, or
  probe the CPU; GMP 6.1.2 failed this way.  a7284466 fixes GMP alone; the
  stdenv itself would be the place for a general fix.  A helper session
  added the hook to the FreeBSD stdenv on fork branch
  `stdenv-freebsd-gnu-config` (fc884fae, from master 378988ac), with which
  GMP 6.1.2 builds without a7284466 on FreeBSD 15.0 (runs 48029234676 and
  48061597779); it rebuilds every FreeBSD package, so it belongs in staging.
  Once it lands, a7284466 can go.
- clang's traditional preprocessor is not GNU cpp's for Haskell source.
  Compared on the 448 modules of base, haskell98 and the compiler that a
  configured 6.2.2 tree preprocesses without generated includes, with the
  driver's flags (gcc 16.2 and clang 21.1 on GNU/Linux, outputs aligned by
  their line markers): clang `-x c` fails on 17 of them (`#-}`); clang
  `-x assembler-with-cpp` fails on none, but left `ASSERT (e)`, `ASSERT2`,
  `WARN` and `FSLIT` calls unexpanded in eight modules.  The first check
  after 03291308 squeezed all whitespace after a line's number, which hid a
  third difference: after a macro call over several lines, or a line ending
  in a backslash, clang indents the next line by its column in bytes, which
  counts a tab as one (UniqFM.lhs line 337 in stage 2 of run 47977791397).
  `cpp/compare.sh` now compares each line's layout column, with Haskell's tab
  stops, and its tokens.  With `clang-cpp.patch` (750b4c7a) and the chain's
  patches applied, clang's output has the layout and tokens of gcc's in 423
  of the 428 modules the build compiles; the other five differ only in
  comments and in a line break within an explicit `{ }` block of
  `Foreign/Storable.hs`.  gcc's output is byte for byte the same with `-x c`
  and `-x assembler-with-cpp` for every module, and with the patch for every
  module but `DriverPipeline.hs` and the three re-indented ones, whose layout
  is the same.  Of the other 776 Haskell files of the tree outside OpenGL and
  GLUT, only a Parsec example and hslibs/object-io (a Windows GUI) differ,
  neither of which is built, and the 28 `package.conf.in` files that
  `inst.nix`'s make preprocesses come out the same.  cpphs (`--cpp`)
  differed from gcc in 54 modules (it leaves macros in comments unexpanded,
  among others), tradcpp writes no line information, and mcpp failed on half
  of the files, so none of them could stand in for GNU cpp; nor could gcc,
  which no Nixpkgs FreeBSD build has made and which would take longer than a
  step.  `linux/clang-chain.nix` builds the chain with `clangStdenv` on
  GNU/Linux, which failed in UniqFM as FreeBSD did.  A helper session (run
  48058204766, branch `ghc-bootstrap/2026-12-08-cpp-skipped-modules`)
  repeated the comparison on stage 2's source at 46791378 through the
  driver's own steps, with unlit and the `#include`d primop tables: the same
  5 of 431 modules differ, and CoreUtils.lhs and PrimOp.lhs, which the first
  comparison skipped, do not.  With `-DDEBUG`, which the chain never
  defines, 7 more keep multi-line `ASSERT` calls on several lines, with the
  same tokens and layout.
- GHC 6.2.2's runtime gets its heap in megablocks of 1 MB, aligned to 1
  MB, from `mmap` at an address it picks, and the chain's
  `rts/patches/0003-mblock-map-window.patch` makes that 0x500000000 and
  refuses any megablock outside the 64 GB from there, which its map of the
  heap covers.  When `mmap` returns another address, `getMBlocks` gives it
  back and maps a larger block anywhere.  GNU/Linux keeps a free address
  hint, but FreeBSD moves a hint that falls where the C heap may grow, up
  to `kern.maxdsiz` (32 GB) above the data segment, to the end of that area,
  and with ASLR (on by default in 15.0) to a random page above it.  So the
  first megablock comes back misaligned, every later one does too, and the
  runtime stops at its first allocation (runs 48015916143 and 48017553397).
  `MAP_FIXED | MAP_EXCL` asks for the address itself and fails, without
  replacing anything, if something is mapped there.  Shared libraries and
  the stack sit just above the C heap's area, which leaves the heap 12 GB.
  Later GHCs take the heap wherever `mmap` puts it, with a map of the heap
  that covers any address, or a reserved range wherever it lies, which the
  chain's fixed window does not allow.
- `gh run download` of the two step 1 caches (3.7 GB) took 8 minutes;
  `actions/download-artifact` within a run is faster.
- Nix 2.35.6 worked on AMD EPYC hosts with anyvm's CPU model and on an Intel
  Xeon 6975P-C and a Xeon Platinum 8573C host with Skylake-Client-v4 (runs
  47816865904, 47830886556, 47837293839), the model that run
  47769721480 of the earlier branch chose for 2.32.

## Files

- `freebsd/build.sh`, `freebsd/sandbox-test.nix`, `freebsd/target.env`: one
  step in the virtual machine
- `.github/workflows/ghc-bootstrap-freebsd-sandboxed.yml` and `-step.yml`:
  the chain of steps; `-probe.yml`: one short step beside it; `-b.yml`: the
  chain of steps in another concurrency group, started by a change to it
- `.github/workflows/ghc-bootstrap-freebsd-mblock.yml`, `rts/mblock-probe.c`:
  where the runtime's megablocks land on FreeBSD 15.0, as the runtime was
  and with `MAP_FIXED | MAP_EXCL`
- `.github/workflows/ghc-bootstrap-freebsd-nix.yml`,
  `nix/getmntinfo-2.35.6.patch`: the patched Nix installer tarball
- `.github/workflows/ghc-bootstrap-freebsd-kqueue.yml`: the reproducer on
  15.0 and 15.1
- `upstream/freebsd-kqueue-fionbio.md`, `upstream/freebsd-kqueue-fionbio.patch`:
  draft FreeBSD report and patch, not filed
- `upstream/libuv-poll-nested-kqueue.md`: draft libuv issue, not filed
- `upstream/kqueue-nonblock.c`: the reproducer
- `.github/workflows/ghc-bootstrap-linux-check.yml`, `linux/target.env`: the
  same attributes on x86_64-linux at the commit of `linux/target.env`
- `hugs/exec-env.hs`: `executeFile` with an environment under Hugs, which
  `build.sh` and the GNU/Linux check run once Hugs is built
- `.github/workflows/ghc-bootstrap-freebsd-stack.yml`: the stack size limits
  of FreeBSD 15.0
- `upstream/hugs-execvpe.md`: draft Hugs pull request, not filed
- `upstream/microhs-freebsd-executable-path.md`: draft MicroHs pull request,
  not filed
- `upstream/ghc-bootstrap-cc.md`: draft pull request for the chain's source
  (andreabedini/ghc-bootstrap), not filed
- `upstream/ghc-bootstrap-clang-cpp.md`: draft pull request for the chain's
  source with `clang-cpp.patch`, not filed
- `upstream/ghc-bootstrap-mmap-exact-freebsd.md`: draft pull request for the
  chain's runtime patches with `rts-mmap-exact-freebsd.patch`, not filed
- `.github/workflows/ghc-bootstrap-linux-clang.yml`, `linux/clang.env`: the
  clang job alone, at its own commit
- `linux/clang-chain.nix`: the chain on `clangStdenv`, for job `clang` of
  the GNU/Linux check
- `cpp/compare.sh`, `cpp/cppnorm.sh`, `cpp/layoutnorm.sh`: the comparison of
  gcc's and clang's preprocessing of GHC 6.2.2's Haskell source
