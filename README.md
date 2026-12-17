<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject's nix flake check on riscv64-linux, natively on RISE

This session runs the `nix flake check` of MutopiaProject master
(f0ea248, Nixpkgs 9166c1c) on RISE `ubuntu-24.04-riscv` runners, to learn
whether the check workflow can run there and what it costs.  cache.nixos.org
has next to nothing for riscv64-linux, so the build closure of the four
checks (lilypond, lint-commits, manual, treefmt) builds from Nixpkgs'
bootstrap tools: about 1,400 derivations, among them the stdenv's GCC,
gfortran, LLVM 20, 21 and 23, GHC 9.10 and 9.12, rustc, Go, OpenJDK, TeX Live
and LilyPond.

## Layout

- `mp/milestones.txt`: the milestones, one workflow step each.
- `mp/gen-chain.sh`: writes the workflow, a chain of RISE jobs that each
  build until 02:50 UTC or for 23 hours and hand on through a file binary
  cache in artifacts.  Adapted from `mb/gen-chain.sh` of session
  `minimal-bootstrap/2026-12-09-riscv64-stdenv`.
- `mp/build.sh`, `mp/plan.sh`: build one milestone, and plan the closure.
- `mp/increment.sh`, `mp/monitor.sh`: copied from that session.

```sh
SEGMENTS=12 bash mp/gen-chain.sh .github/workflows/mutopia-riscv-flake-check.yml \
  mutopia-riscv-flake-check <mutopia-commit> <nixpkgs-commit>
```

## Runs

Running.
