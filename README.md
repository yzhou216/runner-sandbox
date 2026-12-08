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
- 48006349162, in flight when this README was written: Chez's own
  `make test-some-fast` on new and old chez (x86_64), to compare
  `summary` files.  Nixpkgs does not run the mats (`doCheck = false`).
- 48006811260, in flight: `pkgsCross.aarch64-multiplatform.chez` from new
  and old, run with QEMU, boot files compared.  Cross builds skip Chez's
  rebuild, so the new one installs rktboot's boot files as they are.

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

- Read the mats and cross results of 48006349162 and 48006811260.  If the
  new chez fails mats that the old one passes, or the cross chez breaks,
  that blocks the PR.
- Cross: consider using `buildPackages.chez` with `make cross.boot`
  instead of installing rktboot's boot files, as Guix does.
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
