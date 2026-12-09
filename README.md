<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs minimal-bootstrap chain: bit-for-bit reproducibility on aarch64-linux and x86_64-linux

This session rebuilds every non-fixed-output derivation of
`minimal-bootstrap.test` at Nixpkgs commit 2490144f of the fork branch
`minimal-bootstrap-aarch64` and records which of them are not bit-for-bit
reproducible.  It measures only and changes no Nixpkgs code.

- aarch64-linux: nixpkgs is checked out at 2490144f, the baseline outputs come
  from the artifact `nix-cache-aarch64` of run 47870158585 of this repository,
  which built that commit on `ubuntu-24.04-arm`.
- x86_64-linux: the same commit on `ubuntu-24.04`, with cache.nixos.org as the
  source of the baseline outputs.

Each derivation is first realised (from the cache), then rebuilt with
`nix build --rebuild --keep-failed`.  A `--rebuild` whose result differs from
the stored output is a non-reproducible derivation; Nix keeps the new output as
`<output>.check`.  The two outputs are compared with diffoscope, and the report
of each comparison is capped at 2 MB.

`repro/check.sh` derives the list (closure of the test, fixed-output
derivations removed), orders it by dependency depth so that dependencies come
first, and splits it into three parts at the C compiler of the chain and at
glibc.  `repro/aarch64-linux-drvs.txt` and `repro/x86_64-linux-drvs.txt` hold the
lists as evaluated for this commit.  Six jobs run the parts, one job per system
and part, and each uploads its summary table and diffoscope reports.

## Status

The workflow `.github/workflows/minimal-bootstrap-aarch64-repro.yml` is
running.  The results are in the artifact of each job and will be summarised
here when they finish.
