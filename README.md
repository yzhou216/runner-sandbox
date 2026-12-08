<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GHC 6.2.2 bootstrap chain on aarch64-linux after the FreeBSD fixes

Builds `haskell.compiler.ghc622Bootstrap` and its `fixpoint`, `hello`, `fork`
and `compact` tests of yzhou216/nixpkgs `ghc-bootstrap-503150-freebsd-fixes`
at 46791378, natively on an `ubuntu-24.04-arm` runner with the sandbox on and
cache.nixos.org for everything outside the chain.  The commit's FreeBSD
patches (`6.2.2/clang-cpp.patch` and others) apply on every platform, so
aarch64-linux is checked again; the chain passed there at 619fb88b before
them.  `.github/workflows/ghc-bootstrap-aarch64-check.yml` builds the
attributes of `aarch64/target.env` and keeps the log of every failed
derivation as the artifact `logs`.

## Outcome

Pending.
