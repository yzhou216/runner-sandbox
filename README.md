<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# The GHC bootstrap chain on riscv64, built by Nix

This session built the chain of
[nixpkgs#591060](https://github.com/NixOS/nixpkgs/pull/591060) (Hugs ->
MicroHs -> GHC 6.2.2) for riscv64-linux with Nix, using the riscv64 support
on the yzhou216/nixpkgs branch `ghc-bootstrap-503150-riscv64`, and checked it
for a fixed point.  cache.nixos.org has next to nothing for riscv64-linux, so
Nix first builds the stdenv from nixpkgs's riscv64 bootstrap tools.  The work
was split across three kinds of machine:

- QEMU on amd64 `ubuntu-24.04` runners built the stdenv and the chain up to
  GHC's base library.
- A codespace built the stdenv's final gcc.
- RISE `ubuntu-24.04-riscv` runners built the rest natively, after the first
  attempt to build everything on them failed.

## Outcome

The chain builds and reaches a fixed point on riscv64-linux at commit
bc7a8d37 (run 46382661102):

| Comparison | Result |
| --- | --- |
| Stage 3 vs stage 2 | 5 of 220 `.hc` files identical, as on every platform |
| Stage 4 vs stage 3 | 219 identical; `coreSyn/CoreUtils.hc` differs |
| Stage 5 vs stage 4 | All 220 identical |
| Stage 3 vs stage 4 `bin/ghc` | Differ in 17 bytes (aarch64: 17, x86_64: 21) |

The installed compiler builds and passes `tests.hello`.  The artifact
`nix-cache` of run 46382661102 is a file binary cache of every store path,
kept for 14 days.

## Natively from the bootstrap tools (riscv64-nix.yml)

`.github/workflows/riscv64-nix.yml` builds the chain at commit 4ce9145b with
Nix itself on a RISE runner.  After each long stage, every store path goes
into a file binary cache that actions/cache keeps, and the next run resumes
from it.

The stdenv was not finished, so the chain was never reached.  Five of the six
long jobs lost their runner ("The self-hosted runner lost communication with
the server"), and a lost job leaves no log.

- **Run 45089298796** was cancelled to split the build into steps.  The board
  (kernel 5.10.113-scw1, Sv39, 4 cores, 15 GiB, 37 GB free) has the address
  layout that 6.2.2's fixed heap address needs.  With an unlimited stack, the
  libraries map at 0x1556123000, above the end of the heap window at
  0x1500000000.
- **Run 45089536119:** every C compile of the stdenv segfaults.
  - The bootstrap tools' gcc, g++, cpp, collect2 and lto-wrapper are non-PIE
    executables at 0x10000.
  - When they are unpacked, patchelf grows their RPATH and prepends a LOAD
    segment at 0xf000.  That is below the runner's `vm.mmap_min_addr` of
    65536, so the tools run only as root.  patchelf 0.15.0, 0.18.0 and 0.19.2
    all place the new LOAD below 0x10000.
  - This is
    [riseproject-dev/riscv-runner#138](https://github.com/riseproject-dev/riscv-runner/issues/138).
    The open [NixOS/nixpkgs#514892](https://github.com/NixOS/nixpkgs/pull/514892)
    fixes it on the Nixpkgs side.
  - `.github/workflows/bootstrap-tools-probe.yml` (run 45090967386) shows the
    failure.  The compile fails as the runner user, both inside and outside
    the sandbox, and succeeds as root outside it.
- **Run 45091613851:** with the stdenv built as root outside the sandbox, the
  bootstrap compiles run.  The runner was lost 37 minutes in.
- **Run 45105648117:** the runner was lost during the nixpkgs checkout.
- **Run 45107322560:** the stdenv's xgcc stage built in 8 h 37 min and was
  saved.  The runner was lost 6 to 8 hours into the rest of the stdenv.
- **Run 45263033897:**
  - Attempt 1 built and saved the glibc stage in 1 h 43 min, then lost its
    runner about 4 hours into the final gcc.
  - Attempt 2 lost its runner about 10 minutes into the final gcc.

## Under QEMU (riscv64-qemu.yml)

`.github/workflows/riscv64-qemu.yml` runs on amd64 `ubuntu-24.04` runners
(EPYC 9V74).  It sets `extra-platforms = riscv64-linux` and runs
`nix build --argstr system riscv64-linux`, which gives the same derivations
as on the board.  The build runs in chunks of about 5 hours, one at a time,
each saving the file binary cache for the next.

- **Run 45507822604:**
  - Chunk 1 built the stage-4 dependencies.  At its pace, the final gcc
    16.2.0 would take 8 to 9 hours on a runner, so it moved to a codespace
    (below).
  - Chunk 2 lost its hosted runner 3 h 23 min into gcc ("starves it for
    CPU/Memory"), probably from gcc's parallel links.  The workflow has added
    a 16 GB swap file since.
- **Run 45652938847:**
  - A stray run on a release tag deleted this branch's cache entries, because
    `gh cache list` is repository-wide.  So chunk 1 started again from the
    first stdenv stage, and chunk 2 rebuilt xgcc in 4 h 53 min.
  - Chunk 3 failed in three coreutils tests: close-stdin, tac-2-nonseekable
    and follow-stdin.  Ubuntu's QEMU 8.2.2 hands a program started with stdin
    closed its own ELF as stdin
    ([QEMU issue 2448](https://gitlab.com/qemu-project/qemu/-/issues/2448),
    fixed in QEMU 9.1).
  - The workflow has since used Nixpkgs' static QEMU 11.1.2, registered with
    the flags PF, and deletes only its own branch's cache entries.
- **Run 45775554215:**
  - With QEMU 11, coreutils's tests pass and the final riscv64 stdenv built.
  - Then the `now.ck` check of tzdata 2026f failed.  This is a time bomb on
    every platform, which x86_64 escapes only through cache.nixos.org.
  - The chain reaches tzdata only through its fetchers (git, nss-cacert,
    python3).  So the workflow now builds the plan's fixed outputs on amd64,
    from derivations with the same output paths.
- **Run 45828835657:** that step failed on the `nix derivation show` format
  of Nix 2.35.2, which gives a fixed output's hash and method but no path.  It
  now matches outputs by name, hash and method.
- **Run 45873033892:**
  - The sources came from amd64.  GMP, Hugs, MicroHs, happy, GHC's configured
    tree, stage 1 and the RTS built.
  - Then GHC's base failed: stage 1 segfaulted on GHC.Arr.  base.nix runs
    `ulimit -s unlimited`, and QEMU's linux-user mode then gives the program
    its default 8 MiB stack.
  - Since then, `qemu/binfmt-stack.c` runs QEMU with `-s 4000M` as the binfmt
    interpreter, and QEMU is listed in `extra-sandbox-paths`.
- **Run 45939736642** failed only in its stack check, which found two
  outputs of `bash`.
- **Run 45947925080** showed a 4000 MiB stack and built 141 of base's 147
  modules in 5 h 14 min.
- **Run 45987850896** finished base in 5 h 39 min.

## In a codespace (codespace/, riscv64-export.yml)

`codespace/setup.sh` prepares a codespace (standardLinux32gb: 4 cores, EPYC
7763) like the runners: QEMU, single-user Nix and swap.  `codespace/build.sh`
builds attributes there:

1. It starts from the artifact of `riscv64-export.yml` (run 45547286231),
   which uploads the newest cache entry.
2. It uploads the closure of what it built to the prerelease
   `riscv64-import`, which `riscv64-qemu.yml` imports.

A codespace lives for at most 12 hours.  It idles out unless its terminal
shows activity, so the build was streamed through `gh codespace ssh`.

- The stdenv's final gcc built there in about 7.5 hours on 2026-11-25.
  Chunk 2 of run 45652938847 took glibc from its closure.
- Stage 2's second chunk was tried there on 2026-11-28 and abandoned.  The
  codespace runs this chain about 14 times slower than an x86_64 runner, so
  each of stage 2's three chunks would take 11.5 to 12.6 hours, beyond the
  12-hour limit.

## The rest natively on RISE (riscv64-rise.yml)

`.github/workflows/riscv64-rise.yml` builds the rest natively, one step per
milestone.  It starts from the artifact `nix-cache` of run FROM and uploads
its own `nix-cache` after each milestone.  Stage 2 compiles one module at a
time, so the board's load stays low.  The board is about 9 times slower than
an x86_64 runner on this chain.

- **Run 45990474085:**
  - Attempt 1 built haskell98 in 23 min and stage 2's first chunk in 6 h 58
    min.  Then the runner was lost at 03:12 UTC.
  - Attempt 2 built 44 of the 45 modules of the second chunk, then stopped at
    `parser/Parser.hs`.  stage2.nix gave every module 3600 s.  Parser is
    compiled with -Onot and has no fallback, and it takes about 2.5 hours on
    the board (1132 s on x86_64).
  - Commit bc7a8d37 of the nixpkgs branch removes the time limit for compiles
    that have no fallback.
- **Cache eviction:** meanwhile, another session's caches pushed the
  repository past 10 GB, and GitHub evicted every riscv64 cache entry.  The
  workflow has kept its checkpoints in artifacts since, which are not
  evicted.
- **Runs 46203859126 and 46219692640** lost their runners at 03:12 and 03:29
  UTC.  Five jobs on different days were lost between 03:10 and 03:30 UTC.
  So the workflow now ends its builds by 02:00 UTC, and stops at any
  milestone that would not finish in time.  Runs start after 04:00 UTC.
- **Run 46222822895** started from the export's artifact.  It built stage 2
  in three chunks of 7 h 29 min, 6 h (including Parser) and 7 h 25 min, then
  stopped for the deadline.
- **Run 46382661102** started from the artifact of run 46222822895.
  - Attempt 1 failed in the artifact download, on a node crash ("Mutex
    unlocked when destroyed").
  - Attempt 2 built stages 3 to 5 and the fixpoint check in 2 h 29 min, then
    the installed compiler and `tests.hello` in 2 h 45 min.
