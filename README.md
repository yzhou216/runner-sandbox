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

As of 02:45 UTC on 2026-12-08, the FreeBSD stdenv is built (step 2 of run
47847580445, at 21:01 UTC on 2026-12-07), and with the fixes below the chain
builds in the sandbox up to and including GHC 6.2.2's stage 1: Hugs, MicroHs
and cpphs, happy, GMP 6.1.2 with its tests, the configured GHC tree with its
generated sources, the runtime, and stage 1 (7 minutes).  Run 47972579982
continues from stage 1 with base.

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
  (`applyPatches`) names `cc`, which every stdenv has.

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
| 47972579982 | 15.0 | At bb87dab1 (the C compiler as `cc`), from step 1 of 47970184181, with a 280-minute step 1.  Started at 02:40 UTC on 2026-12-08. |
| 47935805082, 47967287530, 47968740620, 47972579838 | x86_64-linux | `ghc-bootstrap-linux-check.yml`: the same attributes at the fixed commits on GNU/Linux, whose derivations the fixes change too.  The first three were cancelled for newer commits after the patched Hugs passed `hugs/exec-env.hs`; 47972579838 builds bb87dab1. |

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
  stdenv itself would be the place for a general fix.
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
  the chain of steps; `-probe.yml`: one short step beside it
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
