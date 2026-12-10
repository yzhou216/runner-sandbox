<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Do the aarch64-linux stdenvs from the hex0 seed and from bootstrap-files converge?

Short answer: it converges where it matters, and not bit for bit.  After
normalising store paths, build-ids and random seeds, the compiler, linker and
assembler of the last stage and every package built with them (coreutils, bash,
gnused, gnugrep, gawk, gnumake, gnutar, xz, gmp, hello, the stage4 binutils)
are identical, and the code of the final GCC (`cc1`, `cc1plus`) is identical.
What differs is the C library, `zlib` and 21 files of the final GCC, and only in
linker and assembler metadata (`.ARM.attributes`, `.note.gnu.property`,
`.symtab` sizes, the 16-byte executable checksum inside `cc1`).  All of it has
one cause: the GCC built in the `xgcc` stage is configured differently on the
two sides, and the outputs compiled by xgcc inherit that.  Nothing in this
comparison points to a bug in Nixpkgs.

Runner: `ubuntu-24.04-arm` for every job.

- Revision A: `yzhou216/nixpkgs` branch `minimal-bootstrap-aarch64`, head
  `2490144f` (12 commits on upstream `ec17a778`).  The aarch64-linux stage0 is
  `minimal-bootstrap` (hex0, stage0-posix, Mes, TinyCC, musl, GCC 4.7, GCC 10,
  GCC 16.2.0, glibc 2.44).
- Revision B: upstream `ec17a778`.  The stage0 is the binary bootstrap-files
  (GCC 15.2.0, binutils 2.44, glibc 2.42, busybox).

## Stage structure

Both revisions run the same `pkgs/stdenv/linux/default.nix` after stage0.
Only the contents of stage0 differ, and with them the compiler that builds
stage1.

| stage | built by | builds |
| --- | --- | --- |
| stage0 | A: minimal-bootstrap, B: bootstrap-files | bootstrap tools (gcc, binutils, glibc, busybox) |
| stage1 | stage0 tools | binutils, patchelf |
| xgcc | stage1 | a GCC configured against the stage0 assembler and glibc |
| stage2 | xgcc | glibc, zlib, and the rest of what stage2 builds |
| stage3 | stage2 stdenv, compiler xgcc | final `gcc-unwrapped`; zlib is inherited, not rebuilt |
| stage4 | stage3 stdenv, compiler: the stage3 GCC | binutils, coreutils, everything else; the final stdenv is a no-op over stage4 |

Which compiler built each output decides where differences can appear: a
file built by xgcc carries xgcc's choices, a file built from stage4 onwards
carries only the choices of the stage3 GCC.

## Method

`converge/trees.sh` evaluates a manifest (`converge/outputs.nix`) of the
requested outputs and of the ladder through `stdenv.__bootPackages`, realises
the derivations, and archives every labelled output.  `converge/compare/` is a
Rust tool without dependencies that maps the store paths of A to those of B by
name and reference signature, rewrites the 32-character hashes of A to those
of B inside copies of both trees, and then compares file by file.  It also
rewrites the `-frandom-seed=` values that the compiler wrapper derives from the
first ten characters of each output hash.  An ELF file is compared section by
section, an archive member by member, and a debug file by the `readelf` dump of
its DWARF with string offsets removed.  Build-id notes and debug links are
masked, and `lib/debug/.build-id` files are paired by build-id.  The tool
classifies each file as identical, path-only, build-id-only, compressed-only,
or differing.  `converge/diff.sh` runs `diffoscope` on the labels that still
differ.

Results: `converge/results/summary.tsv` (one row per labelled output),
`signatures.tsv` (differences grouped by shape), `files.tsv` (every file that
is not identical), `mapping.tsv` (the A to B path map).

## Results

The labels `final/*` are the requested outputs, and `stdenv.cc.cc` is the
same derivation as `gcc-unwrapped`.  Counts are files in the output.

| output | files | after normalisation | cause of what remains |
| --- | --- | --- | --- |
| bash, bashNonInteractive | 173, 47 | identical except build-id | none |
| coreutils (out) | 112 | identical except build-id (2 files) | none |
| coreutils (debug) | 177 | identical except 1 debug file | store path of `gmp-with-cxx-dev` in the DWARF line table, see below |
| gnused, gnugrep, gawk, gnumake, gnutar, xz, hello, gmp | 96 to 144 each | identical | none |
| `stdenv.cc.bintools.bintools` (stage4 binutils) | 603 | identical | none |
| `gcc-unwrapped` out (`stdenv.cc.cc`) | 1746 | 1722 identical, 3 path-only, 21 differ | 19 files differ in `.ARM.attributes` alignment only, `cc1` and `cc1plus` also in the 16-byte executable checksum in `.rodata` |
| `gcc-unwrapped` lib, libgcc, info, man | 45, 3, 11, 15 | identical or path-only | none |
| `gcc-unwrapped` checksum (inputs of the checksum) | 92 | 3 identical, 89 differ | `.ARM.attributes` present only in A, and the debug sections that follow from it |
| `stdenv.cc.libc` out | 1058 | 769 identical, 287 differ | `.ARM.attributes` alignment (277), start files and `libc.so.6` with `.ARM.attributes` only in A, and `.note.gnu.property` only in B |
| `stdenv.cc.libc` bin, getent, static, debug | 23, 2, 14, 1666 | 26 differ | same two causes, plus the `configure` shebang in the debug source overlay (below) |
| `zlib` out, static | 2, 16 | 2 differ | `.ARM.attributes` only in A, zlib is built in stage2 by xgcc and inherited unchanged to the end |

The one residual file in `coreutils#debug` differs only because the line table
names `gmp-with-cxx-6.3.0-dev`, a build input that no labelled output
references, so the path map has no entry for it.  After rewriting the two
hashes by hand the readelf dumps of the two files are identical (1,602,439
lines).  The debug source overlays carry the `configure` script of the
package with the shebang of the build shell: `bash-static` in A, the
bootstrap-tools `sh` in B.  This is the stage0 shell that ran `patchShebangs`
for packages built in stage2, so it is a stage0 path and not a code
difference.

### Where the differences enter

The ladder rows of `summary.tsv` give the stage that first differs.

- stage1 `binutils-unwrapped` and `patchelf` differ: they are compiled by the
  stage0 compilers, GCC 16.2.0 and glibc 2.44 against GCC 15.2.0 and glibc
  2.42 (machine code, `.comment`, section layout, `.ARM.attributes`).  This is the
  expected, unavoidable difference of the seeds.
- `xgcc` differs for a configure reason.  Diffing the generated `auto-host.h`
  shows `HAVE_AS_AEABI_BUILD_ATTRIBUTES` defined in A and undefined in B, plus
  `TARGET_GLIBC_MINOR` 44 against 42 and the dynamic linker path.  With the
  macro defined the compiler writes `aeabi_feature_and_bits` into
  `.ARM.attributes` of every object, and without it the same information
  appears as `.note.gnu.property` on the files that carry it.  When no input
  object has the section, ld creates `.ARM.attributes` with alignment 4, and
  when some do, it merges them with alignment 1.
- stage2 `glibc` and `zlib` are compiled by xgcc, so they inherit the
  difference.  The stage1 binutils are reused by xgcc and stage2 with the
  same differences as in stage1, and the stage4 binutils, built later by the
  stage3 GCC, do not differ at all.
- stage3 `gcc-unwrapped` is compiled by xgcc, which explains its 21 files.
  The code of `cc1` and `cc1plus` is the same in both.  Their 16-byte
  `executable_checksum` differs because GCC derives it from the objects of the
  compiler itself (`checksums/cc1-checksum.o` and its inputs), which differ in
  `.ARM.attributes` only, as the `checksum` output shows.
- stage4 outputs and everything the final stdenv builds are compiled by the
  stage3 GCC, which has the same configuration on both sides, and are
  identical.

### Nondeterminism

- A against A: the tree of the from-scratch build in run 48370134275 (433
  derivations built, the whole hex0 chain) against a tree assembled from the
  binary cache of the earlier runs 47870158585 and 47919924678 (190 paths
  taken from it, 7 derivations built again).  Both hold the same store paths,
  and 22156 entries compare with no difference, so the hex0 chain is
  reproducible at this level.
- B with `nix-store --realise --check` of `stage2/glibc`, `xgcc/gcc-unwrapped`,
  `final/stdenv.cc.cc` and `final/coreutils` (run 48431601461): no
  difference, so none of the A to B differences above is nondeterminism.
- A with `--check` of `stage2/glibc`, `xgcc/gcc-unwrapped` and
  `final/stdenv.cc.cc` (run 48467724463): all three succeed, so side A is
  deterministic as well and the A to B differences are not noise.

## What this shows, and what it does not

It shows, for aarch64-linux and these sources, that a GCC 16.2.0 compiled from
the hex0 seed (through the minimal-bootstrap chain and xgcc) and one compiled
through the Nixpkgs binary bootstrap-files produce machine code for the final
compiler, its linker and assembler, and the whole stage4 userland that is
identical after normalising store paths, build-ids and random seeds.  That is
the outcome of diverse double compiling in Wheeler's sense, applied at the
level of the Nixpkgs stage ladder: the same source is built by two
unrelated lineages of compilers, and the code agrees.  An attack that
inserted a self-propagating backdoor into only one lineage would show up here
as a difference.

It does not show the following.

- It is not bit-for-bit identity.  The 21 files of the final GCC, the C
  library and zlib differ in metadata, and the final GCC's `executable_checksum`
  differs.  Those differences are explained, but a strict DDC check would
  want the xgcc configuration to match first.
- The lineages are not fully independent.  Both runs use the same Nixpkgs
  expressions, the same source tarballs (fixed-output hashes), the same patches
  and the same stage ladder.  An attack in a source tarball or in a Nixpkgs
  expression is not detected.  Revision B's lineage is also not a clean
  second root: bootstrap-files is a blob, so agreement says that the blob
  contains no attack that the hex0 chain lacks, not that either is clean.
- The comparison covers aarch64-linux outputs selected in the task.  The
  ladder rows cover the stages in between, other packages were not compared.
- Hardware, the kernel and the Actions runner image are shared, and the
  builds ran in the Nix sandbox on the same runner type.
- Nothing here changes Nixpkgs, and no bug in Nixpkgs was found.  Making xgcc
  agree would need either the stage0 assembler to be probed as the same
  feature set or the probe result to be fixed in the expression, which would
  be a deliberate change and not an accident.

## Runs

| run | workflow | result |
| --- | --- | --- |
| 47870158585, 47919924678 | earlier session (`minimal-bootstrap/2026-12-07-aarch64`) | `nix-cache-aarch64` artifact, the binary cache of side A |
| 48370134275 | `converge-trees` | trees of A and B.  The side-A cache substituter was added to `nix.conf` after the daemon started and was ignored, so A was built from scratch, which gave a second build of A |
| 48431601435 | `converge-compare` | failed: the step ended on a closed pipe (exit 141), fixed in 4f6598a |
| 48436000953 | `converge-compare` | normalised comparison and `diffoscope`, artifact `compare-result` |
| 48431601461 | `converge-repro` | B `--check` of `stage2/glibc`, `xgcc/gcc-unwrapped`, `final/stdenv.cc.cc` and `final/coreutils`: all four succeed, that is, deterministic.  The A checks in this run failed at once because the derivations were not written (fixed in 101170d), and `a-cached` failed in its last step, the same comparison was done by hand |
| 48467724463 | `converge-repro` | A `--check` of `stage2/glibc`, `xgcc/gcc-unwrapped` and `final/stdenv.cc.cc`: all three succeed |
