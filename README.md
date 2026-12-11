<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Chez Scheme and Racket CS in Nixpkgs built without the pre-built boot/pb boot files, via Racket BC and rktboot

Nixpkgs branch: yzhou216/nixpkgs `chez-bootstrap-racket-bc`, head
`bcb6e68cbe78809682ec49c2f0899e867a147a29`, on NixOS/nixpkgs
`195077c3c01240c61766c4a629d669cf7a3bf8cf`, three commits:

1. `racket-bc: init at 9.3`: Racket BC 3m from the racket-minimal 9.3
   source, C only (`--enable-bconly`, `--enable-xonx` on Darwin), with
   `src/ChezScheme/boot` deleted.
2. `chez: build boot files from source with racket-bc`: deletes `boot/`,
   unpacks `src/rktboot` from the Racket source and runs it with racket-bc
   (`--machine` only when cross-compiling), then the normal Chez build
   rebuilds itself from those boot files until unchanged.
3. `racket, racket-minimal: build chez scheme boot files with racket-bc`:
   deletes `src/ChezScheme/boot` and passes `--enable-racket=<racket-bc>`,
   which Racket's own build uses only to run rktboot.

The derivations of the head are the ones the runs below built
(`racket-bc` 8qjmq..., `chez` 158jl..., `racket-minimal` 2cl8j...,
`racket` lwr1x... on x86_64-linux).  The tested commits were
`c4f394704cb2` (chez, Linux), `e2c145cda7d0` (Darwin) and `3187d7aac0f9`
(racket), the same trees before the fixup was folded in.

## Runs

- 47968840830 (cancelled by the next push): x86_64-linux and aarch64-linux
  build racket-bc, chez, chez-srfi, chez-matchable, idris2 (x86_64);
  macos-15 failed because Racket refuses `--prefix` on macOS without
  `--enable-xonx`.  Byte comparison of boot files: everything differs.
- 47970409641, success: macos-15 (aarch64-darwin) with `--enable-xonx`:
  racket-bc 7 min, chez 10 min (rktboot 9.8 min), chez-srfi.
- 47970668764, failure: startup.inc check; minimal Racket has no `raco make`.
- 47972852530, success: `src/bc/src/startup.inc` (flattened expander, the
  one generated input of Racket BC) regenerated with racket-bc from the
  expander sources is byte-identical to the shipped one.
- 47972852458, "failure" by design of compare.sh: builds pass on x86_64
  (racket-bc 3 min, chez 4 min, rktboot under 3 min) and aarch64 (racket-bc
  6 min, chez 11 min); idris2, chez-srfi, chez-matchable,
  chez.tests.version build.  The comparison step fails because new and old
  boot files differ structurally (see below).  The macos-15 job used the
  commit without `--enable-xonx` and failed as expected.
- 47973441837, success: racket-minimal (5 min x86_64, 14 min aarch64) runs
  rktboot (`Writing ta6le/petite.boot`), reports `chez-scheme`;
  racket-minimal.tests on both, racket and racket.tests on x86_64.
- 48006349162, success: Chez's own `make test-some-fast` on new and old chez (x86_64,
  17 minutes each): status 0 for both, `summary`, the three `errors-*` files
  (byte-identical) and the empty `report-*` files are identical.  The new
  build's log shows two `$fasl-file-equal?` exceptions from the build's own
  fixed point passes (the structural differences described below), which the
  build tolerates.  Nixpkgs does not run the mats (`doCheck = false`).
- 48006811260, failure: the `cross` step builds `pkgsCross.aarch64-multiplatform.chez`
  from new and old.  New built (5 minutes, `Writing tarm64le/petite.boot`,
  `Configuring for tarm64le`), reported 10.4.1 and ran `fib 25` = 75025 under
  QEMU.  Old (master `195077c3c012`) failed, and `set -e` ended the script:
  `Configuring for tarm64le, and will create boot files via pb`, `checking
  boot files for tarm64le against pb`, `Configuring for pb to run on a6le`,
  `libz configure failed`.  The failure is master's, not the branch's; see
  Cross build.

- 48673776327 (session branch `chez-bootstrap/2026-12-10-cross`), failure: the
  reworked cross check at nixpkgs `bcb6e68cbe78`; the old build now only
  records its failure.  The new cross chez passed the smoke test up to the
  `ffi` check, which failed on a mistake in the script (no
  `load-shared-object "libc.so.6"`).
- 48676146837, failure: a vector literal in the script's fasl check was not
  quoted (R6RS).  Script mistakes only; the script was then run against a
  native chez on the host to confirm every check passes.
- 48677217607, success: cross check at `bcb6e68cbe78`.  New
  `pkgsCross.aarch64-multiplatform.chez` builds in 7 minutes and under QEMU
  passes all 14 checks of `smoke.ss` (machine type `tarm64le`, fib, bignums,
  flonums, string ports, eval, interpret, syntax-case, threads, ffi via libc,
  `compile-file` and `load`, fasl round trip, `collect`, R6RS library
  import).  Old fails as before (`source-boot-dirs.txt` lists only `pb`, and
  the kept `pb/zlib/configure.log` shows why; see Cross build).  The derivation
  paths of the native attributes are unchanged: racket-bc `8qjmq...`, chez
  `158jl...`, racket-minimal `2cl8j...`, racket `lwr1x...`.
- 48673776624, "failure" by design of compare.sh: native build at
  `bcb6e68cbe78` (`target.env` now names the head): racket-bc, chez,
  chez-srfi (chez-matchable and idris2 on x86_64) build on x86_64-linux
  (racket-bc 2 min, chez 3 min), aarch64-linux (6 and 10 min) and
  aarch64-darwin (macos-15, 6 and 10 min).  Only the `compare` step fails.
  racket-minimal and racket were not rebuilt: their derivations are
  identical to the ones 47973441837 built.

## Cross build

- Master's `pkgsCross.aarch64-multiplatform.chez` does not build (checked at
  `195077c3c012`).  The Chez source ships boot files only in `boot/pb`, no
  `boot/tarm64le`, so `./configure --cross -m=tarm64le` says "will create
  boot files via pb": Chez configures the portable machine for the build
  platform (`--pb`, "to run on a6le") and builds it, with `CC` set to the
  cross compiler by Nixpkgs.  `pb/zlib/configure.log`:
  `aarch64-unknown-linux-gnu-gcc -c -m64 -msse2 -O2 -fPIC ztest164.c`
  fails with `unrecognized command-line option '-m64'`, so `./configure`
  aborts with "libz configure failed".  The native build is not affected
  because there `CC` is the build compiler.
- The branch does not introduce this and fixes it for this case: rktboot
  takes `--machine tarm64le` and writes `tarm64le/petite.boot` and
  `scheme.boot` for the target on the build platform, so Chez finds boot
  files for the machine type and skips the pb step.  The cross build then
  compiles the C kernel with the target compiler and installs those boot
  files.  They are the rktboot output as it is; Chez's fixed point (an
  equal-to-itself check by running the new system) cannot run for a cross
  build, as for boot files made via pb.
- Not done: building the target boot files with a fixed-point build of the
  native chez (`make cross.boot SCHEME=<native chez>`, as Guix does).  That
  would give cross boot files from the fixed-point lineage, but the QEMU
  results above show nothing wrong with the rktboot output.

## Boot file comparison

- Bytes never match: gensym unique names come from `/dev/urandom` per
  session (`S_unique_id`), so two builds of the same chez differ.
- With `$fasl-file-equal?` (the fixed point check of the Chez build): two
  builds from boot/pb are equal (old vs old2); the rktboot-built chez is
  not equal to them (petite.boot: sharing2 at entry 5; scheme.boot: code at
  entry 5), on x86_64 and aarch64, for the installed native boot files and
  for pb boot files regenerated with `make bootquick XM=pb`.  Neither
  regenerated pb set matches the shipped boot/pb structurally either.
- Cause: host objects survive the fixed point because the compiler reuses
  the record types of the running system.  rktboot names `#!base-rtd`
  `$base-rtd` (Chez: `base-rtd`), shares parent field descriptors with
  subtypes, uses a name object distinct from the uid for some
  nongenerative types, and one init body in petite.boot stores a sequence
  in a different order.  `drafts/racket-rktboot-fixpoint.md` is a draft
  report for Racket, not posted.
- Guix: no published comparison of its rktboot boot files with boot/pb
  was found (issues 70065 and 57593, racket.discourse.group/t/950).

## Next steps

- Mats (48006349162) and cross (48677217607) results are in: new chez passes
  the same mats as old, and the cross chez builds and runs, so neither blocks
  the PR.  Mention in the PR that master's cross build is broken by the pb
  step (see Cross build) and that the branch fixes it as a side effect.
- Cross: `make cross.boot` with the native chez (as Guix does) is an option
  only if reviewers want the fixed-point lineage for cross boot files.
- Optionally patch rktboot (base-rtd name and the other traits) so that
  the fixed point matches the boot/pb lineage; until then the boot files are
  functionally built from source but not equal to the upstream lineage.
- chez-racket (2021 fork) is only an unreachable fallback in idris2 and
  could be dropped separately.
- `drafts/nixpkgs-pr.md`: PR draft, not opened.

## Files

- `.github/workflows/chez-bootstrap-racket-bc.yml`, `chez-bootstrap/build.sh`,
  `compare.sh`, `pb.nix`, `fasl-equal.ss`, `target.env`: Linux builds and
  comparison
- `.github/workflows/chez-bootstrap-darwin.yml`, `chez-bootstrap/darwin.env`:
  the Darwin job
- `.github/workflows/chez-bootstrap-racket.yml`, `chez-bootstrap/racket.sh`,
  `racket.env`: Racket CS
- `.github/workflows/chez-bootstrap-startup-inc.yml`,
  `chez-bootstrap/startup-inc.sh`: the startup.inc check
- `.github/workflows/chez-bootstrap-mats.yml`, `chez-bootstrap/mats.nix`: mats
- `.github/workflows/chez-bootstrap-cross.yml`, `chez-bootstrap/cross.sh`:
  cross build
