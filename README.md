<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GHC 6.2.2 bootstrap chain: do the FreeBSD fixes change what gcc builds on x86_64-linux?

The from-source GHC 6.2.2 bootstrap chain of nixpkgs#591060 (hugs, MicroHs,
GHC 6.2.2) at yzhou216/nixpkgs `ghc-bootstrap-503150-freebsd-fixes`
(46791378) adds FreeBSD fixes to `ghc-bootstrap-503150-freebsd` (ed369379),
among them `6.2.2/clang-cpp.patch`, which changes how GHC's driver runs the
C preprocessor on Haskell source (`-x assembler-with-cpp`) and re-indents a
few lines.  This session checks the claim that with gcc on x86_64-linux the
compiled GHC libraries come out the same: it builds GHC 6.2.2's stage 1
compiler and its base and haskell98 libraries at both commits, then compares
the built outputs file by file.

`.github/workflows/ghc-bootstrap-gcc-identical.yml` has one build job per
commit.  Each instantiates `haskell.compiler.ghc622Bootstrap` at its commit,
takes the derivations `ghc-6.2.2-stage1-6.2.2.drv`,
`ghc-6.2.2-base-6.2.2.drv` and `ghc-6.2.2-haskell98-6.2.2.drv` from the
closure and builds them with `nix-store --realise` on an `ubuntu-24.04`
runner, with cache.nixos.org for everything outside the chain and the
sandbox on (`gcc-identical/build.sh`).  The compare job unpacks both
builds, replaces every store hash with `eeee...` in a copy so that the
two builds' differing store paths compare equal, and diffs the file lists
and every file; for a differing archive it compares the members, for an
ELF file the disassembly and strings (`gcc-identical/compare.sh`).  The
store paths of the two builds differ because their inputs do.

Both commits rename the chain's source derivation (`source` to
`ghc-bootstrap-src`) and raise the builders' stack limit (`ulimit -s
unlimited` to `ulimit -s hard`); those are the only differences in the
three derivations' recipes, so the compiled code should be identical.

## Status

Running.  Results go here.

## Rerun

Push a change to the workflow or to `gcc-identical/`, or run it from
`gh workflow run` on this branch; the report is the artifact `report`.
