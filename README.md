<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs minimal-bootstrap chain: bit-for-bit reproducibility on aarch64-linux and x86_64-linux

This session rebuilds the non-fixed-output derivations of
`minimal-bootstrap.test` at Nixpkgs commit 2490144f of the fork branch
`minimal-bootstrap-aarch64` and records which of them are not bit-for-bit
reproducible.  It measures only and changes no Nixpkgs code.

- aarch64-linux: nixpkgs is checked out at 2490144f, and the baseline outputs
  come from the artifact `nix-cache-aarch64` of run 47870158585 of this
  repository, which built that commit on `ubuntu-24.04-arm`.
- x86_64-linux: the same commit on `ubuntu-24.04`, with cache.nixos.org as the
  source of the baseline outputs.

For each derivation a job first realises the stored output, then rebuilds it
with `nix build --rebuild --keep-failed`, and compares the two outputs.  A
differing output is kept by Nix as `<output>.check`; the jobs remove that copy
after the comparison to save disk, and the comparison reports stay in the
artifacts.  The reports taken with diffoscope are capped at 2 MB.

`repro/check.sh` derives the list (the closure of `minimal-bootstrap.test` with
fixed-output derivations removed), orders it by dependency depth with
dependencies first, and splits it into three parts at the C compiler of the
chain and at glibc.  `repro/aarch64-linux-drvs.txt` and
`repro/x86_64-linux-drvs.txt` hold the lists as evaluated for this commit, 320
and 319 derivations.  The workflow
`.github/workflows/minimal-bootstrap-aarch64-repro.yml` runs the six parts and
uploads one summary per part.

Two runner problems shaped the result.  The default build of diffoscope on
aarch64 fails in the `libhwy` tests, so the first aarch64 run recorded only
`diff -rq` lines.  The second workflow,
`.github/workflows/minimal-bootstrap-aarch64-repro-diffs.yml`, tried to rerun
the lost part with `diffoscope.override { enableBloat = false; }`, but the
reduced diffoscope still spent hours in dependencies on the arm runner.

## Runs

| Run | Workflow | Outcome |
| --- | --- | --- |
| 48374509395 | minimal-bootstrap-aarch64-repro | x86 parts 1, 2 and 3 succeeded, aarch64 parts 1 and 2 succeeded; the runner of aarch64 part 3 was lost at 2 h 35 min before it uploaded its artifact |
| 48449079320 | minimal-bootstrap-aarch64-repro-diffs | rerun of aarch64 part 3 and of the aarch64 python; the python job was cancelled by its timeout while building diffoscope, and part 3 did not reach the rebuilds |

## Results

All checked derivations rebuilt to an identical store path except the three
below.  "differs" means that `nix build --rebuild` produced an output with a
different hash from the stored output.

| derivation | aarch64-linux | x86_64-linux | first difference |
| --- | --- | --- | --- |
| `bash-5.3` | reproducible | differs | `bin/bash`: one instruction of `here_document_to_fd` differs, `cmp $0x10000,%rax` against `cmp $0x200,%rax` at `/build/bash-5.3/redir.c:454` |
| `gcc-cxx-4.6.4` | reproducible | differs | `lib64/libstdc++.a`: the archive symbol table from `nm --print-armap` differs, for example `__cxa_pure_virtual in pure.o` against `_ZN10__cxxabiv119__terminate_handlerE in eh_term_handler.o` |
| `python-3.14.6` | differs | differs | `bin/python3.14`: the ELF build ID and the embedded build date differ on x86_64, `Dec 9 2026 20:08:32` against `Nov 7 2026 17:40:25`; on aarch64 `diff -rq` reports `bin/python3` |

Counts:

- aarch64-linux: 307 of the 320 derivations were checked, 306 reproducible and
  1 non-reproducible (`python-3.14.6`).  The 13 derivations of part 3 (`glibc`,
  the GCC on glibc with its wrapper, `bison-get-version-3.8.2` and the test
  derivations) were not checked.
- x86_64-linux: all 319 derivations were checked, 316 reproducible and 3
  non-reproducible (`bash-5.3`, `gcc-cxx-4.6.4` and `python-3.14.6`).  The 13
  derivations of x86_64 part 3, including `glibc` and the GCC on glibc, all
  reproduced.

## What could not be checked

- aarch64 part 3, the 13 derivations at depth 136 and above: `glibc-2.44`,
  the GCC on glibc and its wrapper, `gcc-wrapper-simple-program-16.2.0`,
  `bison-get-version-3.8.2`, and the four test derivations with their builders.
  The first runner was lost before it uploaded, and the rerun spent its five
  hour limit fetching and building the reduced diffoscope, so it never reached
  the rebuilds.  A rerun of `repro-diff/rebuild.sh aarch64-linux 3` without the
  diffoscope build would be the next step; the 13 names are the last 13 lines
  of `repro/aarch64-linux-drvs.txt` in depth order.
- diffoscope reports for aarch64: the aarch64 diffoscope does not build with
  its default optional tools, and the reduced one did not become available in
  time, so aarch64 differences have `diff -rq` lines only.

## Artifacts

- `repro-aarch64-linux-part1`, `repro-aarch64-linux-part2`,
  `repro-x86_64-linux-part1`, `repro-x86_64-linux-part2`,
  `repro-x86_64-linux-part3` hold `summary.tsv` and the per-derivation logs,
  plus the diffoscope reports on x86_64.
- `repro2-aarch64-python` holds the log of the reduced diffoscope build.
