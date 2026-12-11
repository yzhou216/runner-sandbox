<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# ghc-bootstrap: Nixpkgs' GHC 9.4.8 booted from the source-built 9.0.2, built and tested

Nixpkgs' `haskell.compiler.ghc948` with `bootPkgs = haskell.packages.ghc902Bootstrap`
on x86_64-linux, from the yzhou216/nixpkgs branch
`ghc-bootstrap-503150-ghc948` (one commit on `ghc-bootstrap-503150-climb`),
and a draft of its pull request in `drafts/pr.md`.

`ghc948/test.nix` builds the compiler, `hello`, `zlib`, `file-embed`,
`unix-time` and `aeson` of `haskell.packages.ghc948`, and a program using
Template Haskell, a C source file and a foreign import, compiled with
`ghc`, `ghc -threaded` and `ghc -dynamic`.  The workflow
`ghc-bootstrap-ghc948.yml` takes the binary cache artifact `nix-cache-2` of
run 48306480423 (the chain from 6.2.2 to 9.0.2 and `ghc948`), builds the rest
one derivation at a time with the Nix sandbox on, and writes the seconds
each derivation took to `logs/times.tsv` from the internal-json log.

## Runs

- 48674667374 at the first commit: passed in 28 minutes.  The compiler
  derivation is `qvgy82vpakfirkmhdk6zkzb9a20s8kl5-ghc-9.4.8.drv`, the one
  run 48306480423 built, so `ghc-9.4.8` and the chain were fetched from the
  cache.  100 derivations were built in 1561 s of build time, among them
  aeson (63 s), zlib (36 s) and the test program (4 s), and 62 test suites
  passed.  The longest was vector (193 s).
- 48306480423 (session `ghc-bootstrap/2026-12-09-climb`): the chain and
  `ghc948`.  The derivation times in `drafts/pr.md` are the intervals
  between the start of a derivation and the start of its first dependent in
  that run's `build.log`.
