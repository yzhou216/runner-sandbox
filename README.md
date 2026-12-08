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

## Results

Run 48028508841 on `ubuntu-24.04` built both commits (old job 09:21 to
09:59 UTC, 38 minutes; new job 09:21 to 10:18, 57 minutes) and compared
them (16 seconds).  The run is red because the compare job exits 1 when
any of the three outputs differs, and stage 1 does.  A first run,
48027929831, failed in the build step at once: `build.sh` looked for
`/ghc-6.2.2-base-...` in the closure, but every store path has a hash
between the slash and the name; commit 6e3f9a1 fixed it.

The claim holds: after normalising store hashes, GHC 6.2.2's base and
haskell98 libraries are byte for byte the same when gcc builds them at
either commit.

- base (old `v6nysqni...`, new `g1ipzzhx...`): 531 entries, 496 files,
  file list identical, 496 identical, 0 differing.  That includes all
  147 `.hi` files, the 147 `.hc` files GHC wrote, the sources and both
  archives; `lib/libHSbase.a` has md5 e0e181980b74f83bb4da9277dac38aea
  and `lib/libHSbase_cbits.a` b7d0531ff1541d2b3beefad9e8f481d4 on both
  sides.  File modes are equal too.
- haskell98 (old `3d52qa6f...`, new `w982cafp...`): 61 entries, 61
  files, file list identical, 61 identical, 0 differing (30 `.hi`, 30
  `.hc`, `libHShaskell98.a` with md5 a3cadb3ead28c89b00e373afe68d3eac).
- stage 1 (old `x3y5v7ab...`, new `qswwbzy1...`): differs, 2 of 4
  entries.  `bin/ghc` is 2909896 bytes on both sides but 2008832 bytes
  differ, and `share/ghc.comb` grows from 2493273 to 2493304 bytes with
  1978821 bytes differing.  This is the compiler holding the patch: the
  new `bin/ghc` has the strings `assembler-with-cpp` and `cc` that the
  old one lacks, so the driver's cpp call is what changed.  Its strings
  also name the input's source attribute (`ghc-bootstrap-src` against
  `source`) and MicroHs's own store path, whose derivation differs
  between the branches.

So the difference starts in the compiler, not in the libraries.

## Rerun

Push a change to the workflow or to `gcc-identical/`, or run it from
`gh workflow run` on this branch; the builds are the artifacts
`out-old` and `out-new`, and the comparison is `report` (`report.txt`,
the per-package `*.list.diff`, and `stage1.differing.txt`).
