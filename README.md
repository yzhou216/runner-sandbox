<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs minimal-bootstrap built natively on aarch64-linux from the hex0 seed

This session builds the full-source bootstrap chain of Nixpkgs
(`pkgs/os-specific/linux/minimal-bootstrap`: hex0 seed, stage0-posix,
GNU Mes, MesCC, TinyCC, musl, GCC 4.7, GCC 10, GCC 16, glibc) natively on
`ubuntu-24.04-arm`, from the fork branch `minimal-bootstrap-aarch64` of
`yzhou216/nixpkgs`.  It builds on the earlier aarch64 work of Aleksi
Hannula (Gskartwii): the AArch64 branches of tinycc-bootstrappable and
TinyCC, and the draft port of the Nixpkgs side.

The workflow `.github/workflows/minimal-bootstrap-aarch64.yml` has two
jobs:

- `aarch64` (`ubuntu-24.04-arm`) builds the attributes in `ATTRS` with
  `nix build --keep-going` through `mb/build.sh`, and uploads every new
  store path as the artifact `nix-cache-aarch64`, plus the logs as
  `logs-aarch64`.  With `FROM_AARCH64` set to a run ID, it starts from that
  run's cache.
- `x86` (`ubuntu-latest`) checks that the branch leaves the x86_64-linux
  and i686-linux `stdenv` and `minimal-bootstrap.test` derivations of
  master (`BASE`) unchanged, and realises them from cache.nixos.org.

`patches/` holds upstream-ready patches and cover letters for Mes,
mescc-tools and TinyCC.  They are drafts and were not sent anywhere.

## Runs

| Run | Sandbox commit | Outcome |
| --- | --- | --- |
| 47802185124 | 96d013f | evaluation failed (first attempt) |
| 47802286768 | 3910d42 | M2-Planet failed on the GC draft of Mes |
| 47803734629 | 49bede4 | Mes and tinycc-bootstrappable built; tinycc-mes failed in the assembler (`svc`, `fp`) |
| 47806673503 | a9c8cff | cancelled |
| 47807033903 | ee7e851 | full MesCC switch fix: boot0 segfaulted |
| 47812928408 | d456346 | end-only switch fix: up to tinycc-musl, gawk, diffutils, gnumake-musl and xz built; coreutils-musl failed with "memory full (ifdef)"; x86 job passed |
| 47821568229 | 58f3d42 | cancelled, superseded |
| 47822169275 | c0f8250 | tinycc-mes-boot failed: "incompatible redefinition of 'wchar_t'" in the Mes C library |
| 47826738482 | 580ab6c | RUN9 |
| 47842989426 | a3dcd95 | everything up to binutils and gnumake-musl built, including coreutils-musl and bash; gcc4 failed at once (`tar --strip-components` in its prepare step); x86 job passed |
| 47861399038 | 9d24ff1 | RUNA |
| 47861464978 | e72c776 | RUNB |

Runs up to 47842989426 build commits of the WIP history of the fork
branch, kept as the branch `minimal-bootstrap-aarch64-wip` (its head
113ea038 for runs 47826738482 and 47842989426).  Runs 47861399038 and
47861464978 build the clean series on the branch `minimal-bootstrap-aarch64`
(3d03c7f9, on master ec17a778), starting from the cache of run
47842989426.  The clean series and the WIP head give the same aarch64
derivations, apart from the gcc4 fix.
