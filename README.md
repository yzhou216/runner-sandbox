<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GHC 6.2.2 bootstrap chain on aarch64-linux after the FreeBSD fixes

Builds `haskell.compiler.ghc622Bootstrap` and its `fixpoint`, `hello`, `fork`
and `compact` tests of yzhou216/nixpkgs `ghc-bootstrap-503150-freebsd-fixes`
at d4111423, natively on an `ubuntu-24.04-arm` runner with the sandbox on and
cache.nixos.org for everything outside the chain.  The commit's FreeBSD
patches (`6.2.2/clang-cpp.patch`, `6.2.2/lndir-varargs.patch` and others)
apply on every platform, so aarch64-linux is checked again; the chain passed
there at 619fb88b before them.  `.github/workflows/ghc-bootstrap-aarch64-check.yml`
builds the attributes of `aarch64/target.env` and keeps the log of every
failed derivation as the artifact `logs`.

## Outcome

Run 48113218793 on an `ubuntu-24.04-arm` runner passed at d4111423: the 43
derivations of the chain (Hugs, MicroHs, GMP 6.1.2, GHC 6.2.2 stages 1 to 5,
base, haskell98 and the tests) built in 3 h 52 min, and all five attributes
produced a result, `haskell.compiler.ghc622Bootstrap` and its `fixpoint`,
`hello`, `fork` and `compact` tests.  Nothing failed, so `failed-drvs.txt` in
the artifact is empty, after the step was changed to read only lines that
begin with a failure.  Run 48028542210 passed at 46791378 the same way, in
3 h 53 min, before `6.2.2/lndir-varargs.patch` was added.

The reference run 47725690135, at 619fb88b before the FreeBSD fixes, is no
longer readable (HTTP 404), so these runs compare only with that session's
reported pass at the same attributes.
