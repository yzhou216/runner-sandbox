<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# FreeBSD stdenv with updateAutotoolsGnuConfigScriptsHook rebased on master a4aa6538, built natively on x86_64-freebsd

yzhou216/nixpkgs branch `stdenv-freebsd-gnu-config` (c729ec34, one commit on
NixOS/nixpkgs master a4aa6538, rebased from fc884fae on 378988ac without
conflicts) adds `updateAutotoolsGnuConfigScriptsHook` to the FreeBSD stdenv
and builds gnu-config of the second stage with `dontPatchShebangs`.  The
machinery is that of branch `ghc-bootstrap/2026-12-08-freebsd-gnu-config`
(FreeBSD 15.0 virtual machines on `ubuntu-24.04` runners, Nix 2.35.6 with the
getmntinfo fix, `sandbox = true`, chained steps with binary cache artifacts).
The draft pull request is `drafts/nixpkgs-pr.md`.

## Result

Run 48673816809 (commit 311060a5), one build step, all jobs succeeded:

- Job `base`: GMP 6.1.2 (`gnu-config/gmp612.nix`) on the stdenv of master
  a4aa6538 fails at once with `checking build system type...
  ./configfsf.guess: line 830: /usr/bin/uname: No such file or directory`.
- Step 1 (2026-12-10 23:35 to 2026-12-11 02:47 UTC), resuming from step 2 of
  run 47847580445, which holds the stdenv of master (the derivations of the
  first stage and of master's stdenv are unchanged since 378988ac): 210
  derivations built, from the second stage's LLVM and clang to the final
  stdenv, then GMP 6.1.2, hello, automake, libtool, expat and libffi.  GMP
  6.1.2's log has `Updating Autotools / GNU config script to a newer upstream
  version: ./config.guess`, then `checking build system type...
  x86_64-unknown-freebsd15.0`.  `stdenv-freebsd` (96 paths) and every
  attribute have no bootstrap-archive in their closures; automake's and
  libtool's `config.guess` start with `#! /bin/sh`.

The negative control for the shebang override (run 48061597779 of the
2026-12-08 branch) was not repeated.

## Evaluation (host, before and after)

`stdenv`, `hello`, `gmp`, `python3` and `coreutils` have the same derivation
paths on master a4aa6538 and on c729ec34 for x86_64-linux, aarch64-linux,
x86_64-darwin and aarch64-darwin.  x86_64-freebsd evaluates; its derivations
for stdenv, hello, automake, libtool, expat and libffi equal those of
fc884fae.

## Files

- `.github/workflows/ghc-bootstrap-freebsd-gnu-config.yml` and `-step.yml`:
  the chain of steps and job `base`
- `freebsd/`, `gnu-config/`: one step in the virtual machine and what it builds
- `drafts/nixpkgs-pr.md`: the pull request for NixOS/nixpkgs, not opened
