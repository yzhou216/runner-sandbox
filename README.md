<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Combined aarch64-linux and riscv64-linux minimal-bootstrap series: aarch64 stdenv built natively from the hex0 seed on arm64

This session builds the fork branch `minimal-bootstrap-aarch64-riscv64` of
`yzhou216/nixpkgs`, head 61d2fd3bccb7: the series of
`minimal-bootstrap-aarch64` (12 commits) and `minimal-bootstrap-riscv64` (28
commits) rebased onto Nixpkgs master 759e01e2 and squashed into 32 commits
(13 for aarch64-linux including a README fix, 19 for riscv64-linux).
riscv64-linux is evaluated only here; another session builds its stdenv.

## Workflows

- `minimal-bootstrap-combined.yml`, with the reusable `mb-combined-job.yml`
  (copied from `minimal-bootstrap/2026-12-07-aarch64`, with stages that chain
  by cache artifact):
  - `cached`: builds `minimal-bootstrap.test`, `stdenv`, `hello`,
    `pkgsMusl.stdenv` and `pkgsMusl.hello` on `ubuntu-24.04-arm` from the
    cache artifact of run 47919924678 of the earlier aarch64 session.
  - `scratch1` to `scratch3`: the same attributes from nothing, in chained
    stages of at most 320 minutes; a stage continues only if the one before
    ran out of budget (exit status 124).  One stage was enough.
  - `eval`: on `ubuntu-latest`, compares the x86_64-linux and i686-linux
    derivations of `stdenv`, `minimal-bootstrap.test`, `hello` and
    `pkgsMusl.stdenv` with master, realises the x86_64-linux `stdenv`,
    `minimal-bootstrap.test` and the i686-linux `stdenv` from
    cache.nixos.org, and evaluates the aarch64-linux and riscv64-linux
    `stdenv`, `hello`, `pkgsMusl.stdenv` and `minimal-bootstrap.test` and
    checks that their closures hold no bootstrap-tools, bootstrap-files or
    busybox.
- `drafts/`: pull request title and body, notes, the evaluation logs, and the
  script that adds the Co-authored-by trailer.

## Runs

| Run | Outcome |
| --- | --- |
| 48357355943 | success.  `eval`: the four x86_64-linux and four i686-linux derivations equal those of master; aarch64-linux and riscv64-linux evaluate with no bootstrap files.  `cached`: nothing to build, `hello` and `pkgsMusl.hello` print "Hello, world!" (2 min).  `scratch1`: from nothing, `minimal-bootstrap.test`, `stdenv`, `hello`, `pkgsMusl.stdenv` and `pkgsMusl.hello` all built natively, 1216 new store paths in 2 h 59 min; `hello` and `pkgsMusl.hello` are aarch64 PIE executables on glibc and musl and print "Hello, world!"; the closures of `hello`, `stdenv` and `pkgsMusl.stdenv` hold no path of the bootstrap chain.  `scratch2` and `scratch3` were skipped. |

The aarch64-linux `stdenv` and `minimal-bootstrap.test` derivations of this
series are those of `minimal-bootstrap-aarch64` at 2490144f (checked
locally), so the results of runs 47870158585 and 47919924678 of the earlier
session apply, and the `hello` output path of `cached` and `scratch1` is the
same.

## Local checks

- Every one of the 32 commits evaluates `stdenv` and `minimal-bootstrap.test`
  for x86_64-linux, aarch64-linux and riscv64-linux
  (`drafts/per-commit-eval.txt`).
- x86_64-linux and i686-linux `stdenv`, `minimal-bootstrap.test` and `hello`
  are identical to master (`drafts/drv-equality-local.txt`).
- The riscv64-linux derivations of mes, tinycc-bootstrappable, tinycc-musl,
  gnused-mes, coreutils, gnutar-musl and gnutar-mes, gnumake-musl, gnused,
  linux-headers, gcc-glibc and glibc equal those of `minimal-bootstrap-riscv64`
  at a31a81a6 apart from input store paths; gcc4 differs by one blank line
  in its build script.
- treefmt is clean on the changed files.

## Merge notes

- linux-headers `ARCH` was already the same in both branches
  (`hostPlatform.linuxArch`, `x86` for x86).
- The `dynamicLinkerGlob` of gcc-glibc names aarch64 and riscv64 in one
  conditional.
- gcc4: the aarch64 branch's `gcc/4-source.nix` selects the sources; the RISC-V
  patches and the ucontext fix are its riscv64 branch.
- mes: `sources.json` is the union of both (generated with `gen-sources.sh`
  `ARCHS="aarch64 x86 x86_64 riscv64"`); the wait4 fix is the variable
  `riscv64Fixups`.
- tinycc common, mes and musl: one `libtccNames` list per file for the three
  architectures; `riscv64-asm.nix` holds the RISC-V assembler fixes.

## Left to do

- riscv64-linux `stdenv`: built by `minimal-bootstrap/2026-12-09-riscv64-stdenv`;
  cherry-pick its fixes from `minimal-bootstrap-riscv64-stdenv` into this
  series once it has commits, and drop the riscv64 bootstrap-files then.
- Coordinate with Gskartwii before opening a pull request, see `drafts/NOTES.md`.
