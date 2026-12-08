<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# FreeBSD stdenv with updateAutotoolsGnuConfigScriptsHook built natively on x86_64-freebsd

yzhou216/nixpkgs branch `stdenv-freebsd-gnu-config` (fc884fae, one commit on
NixOS/nixpkgs master 378988ac) adds `updateAutotoolsGnuConfigScriptsHook` to
the default build inputs of the FreeBSD stdenv
(`pkgs/stdenv/freebsd/default.nix`), as the GNU/Linux and Darwin stdenvs have
it, so that autotools packages stop running their own old `config.guess`.
This session built that stdenv from the cached first stage in FreeBSD 15.0
virtual machines on `ubuntu-24.04` runners, with the machinery of branch
`ghc-bootstrap/2026-12-07-freebsd-sandboxed` (Nix 2.35.6 with the getmntinfo
fix, the jail sandbox, chained 280-minute steps with binary cache artifacts;
see that branch's README for its pitfalls), then GMP 6.1.2 with its old
`config.guess` and a few autotools packages.  The draft pull request is
`drafts/nixpkgs-pr.md`.

## The change

- `mkStdenv` puts `prevStage.updateAutotoolsGnuConfigScriptsHook` among
  `extraNativeBuildInputs` when the previous stage has it, as `stageFun` of
  the GNU/Linux stdenv does.  The first stage (`freebsd-boot-0`) goes
  without: its previous stage is the bootstrap tools.  The second stage gets
  the first stage's hook and the final stdenv the second stage's.  There is
  no cycle: each hook's gnu-config is built by the stage before.
- The second stage builds gnu-config with `dontPatchShebangs`, so that the
  hook of the final stdenv copies scripts with `#! /bin/sh`, as the
  bootstrap stages of the GNU/Linux and Darwin stdenvs do (both set
  `dontPatchShebangs=1` in the stages whose shell is the bootstrap tools').  Otherwise their `#!`
  line names the second stage's shell, which is the bootstrap tools' bash.
  automake and libtool install `config.guess` with `dontPatchShebangs` set,
  so they would keep that reference (job `no-override` below).
- Evaluation (local, before and after): `stdenv`, `hello`, `gmp`, `openssl`,
  `automake`, `libtool`, `python3` and `coreutils` give the same derivations
  on x86_64-linux, aarch64-linux and aarch64-darwin, and so do
  `pkgsCross.x86_64-freebsd.{stdenv,hello,gmp}` from x86_64-linux.  On
  x86_64-freebsd, `stdenv-freebsd-boot-0` and its clang stay the same;
  `stdenv-freebsd-boot-1`, its clang and everything after change.
  x86_64-darwin no longer evaluates on master, with or without the change.

## Status

Done for the change itself: GMP 6.1.2 fails on the stdenv of master and
builds on the stdenv with the hook, and the stdenv, hello, automake, libtool,
expat and libffi build, with no bootstrap tools in any of their closures.
Without the second stage's gnu-config override, automake and libtool
reference the bootstrap tools.  Nothing is left running.

## Runs

| Run | Commit | Outcome |
| --- | --- | --- |
| 48029234676 | 04787e80 (fc884fae before a comment fix; same derivations) | Job `base`: GMP 6.1.2 (`gnu-config/gmp612.nix`, the chain's GMP without a7284466) on the stdenv of master 378988ac, from step 2 of run 47847580445, fails at once: `checking build system type... ./configfsf.guess: line 830: /usr/bin/uname: No such file or directory`.  Step 1 (AMD EPYC 9V45 host, 09:30 to 12:31 UTC on 2026-12-08), from the same cache: 210 derivations built, from the second stage's LLVM and clang to the final stdenv, then GMP 6.1.2, hello, automake, libtool, expat and libffi.  GMP 6.1.2's log: `Updating Autotools / GNU config script to a newer upstream version: ./config.guess`, then `checking build system type... x86_64-unknown-freebsd15.0`.  `stdenv-freebsd` (96 paths) and every attribute have no bootstrap-archive in their closures; automake's and libtool's `config.guess` start with `#! /bin/sh`, as on GNU/Linux.  Cache `nix-cache-1`: 3266 paths, 3.2 GB. |
| 48061597779 | fc884fae | Job `base` again: the same failure.  Step 1, from step 1 of 48029234676: every attribute substituted, the same output paths.  Job `no-override` at 432ff78b (branch `stdenv-freebsd-gnu-config-no-override`: 04787e80 with the second stage's gnu-config override removed), from step 1 of 48029234676 (12:40 to 16:06 UTC): 127 derivations built, from the second stage's LLVM and clang on, which depend on the second stage's gnu-config through libtool, ncurses, libffi, libxml2 and others.  automake's and libtool's `config.guess` then start with `#!/nix/store/h66b9i8z...-bash/bin/bash`, the bootstrap tools' bash (a `linkBootstrap` path), and each closure holds bootstrap-archive: the override is needed. |

## Files

- `.github/workflows/ghc-bootstrap-freebsd-gnu-config.yml` and `-step.yml`:
  the chain of steps, job `base` (GMP 6.1.2 on the stdenv of the parent
  commit, which must fail on `/usr/bin/uname`) and job `no-override` (automake
  and libtool without the shebang override, which must reference the
  bootstrap tools)
- `freebsd/build.sh`, `freebsd/sandbox-test.nix`, `freebsd/target.env`: one
  step in the virtual machine; `build.sh` writes `logs/checks.txt` with the
  installed `config.guess` files, their `#!` lines and whether each closure
  holds bootstrap-archive
- `gnu-config/targets.nix`, `gnu-config/gmp612.nix`: what the steps build
- `drafts/nixpkgs-pr.md`: the pull request for NixOS/nixpkgs, not opened
