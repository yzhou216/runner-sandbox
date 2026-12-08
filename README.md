<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# FreeBSD stdenv with updateAutotoolsGnuConfigScriptsHook built natively on x86_64-freebsd

yzhou216/nixpkgs branch `stdenv-freebsd-gnu-config` adds
`updateAutotoolsGnuConfigScriptsHook` to the default build inputs of the
FreeBSD stdenv (`pkgs/stdenv/freebsd/default.nix`), as the GNU/Linux and
Darwin stdenvs have it, so that autotools packages stop running their own old
`config.guess`.  This session builds that stdenv from Nixpkgs' FreeBSD
bootstrap tools in FreeBSD 15.0 virtual machines on `ubuntu-24.04` runners,
with the machinery of branch `ghc-bootstrap/2026-12-07-freebsd-sandboxed`
(Nix 2.35.6 with the getmntinfo fix, the jail sandbox, chained 280-minute
steps with binary cache artifacts; see that branch's README for its
pitfalls), then GMP 6.1.2 with its old `config.guess` and a few autotools
packages.

## Status

In progress.

## Files

- `.github/workflows/ghc-bootstrap-freebsd-gnu-config.yml` and `-step.yml`:
  the chain of steps, and job `base`, GMP 6.1.2 on the stdenv of the parent
  commit
- `freebsd/build.sh`, `freebsd/sandbox-test.nix`, `freebsd/target.env`: one
  step in the virtual machine
- `gnu-config/targets.nix`, `gnu-config/gmp612.nix`: what the steps build
