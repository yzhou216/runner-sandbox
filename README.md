<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Go in Nixpkgs bootstrapped from gccgo instead of the go.dev binary, x86_64-linux and aarch64-linux

Nixpkgs commit: yzhou216/nixpkgs `49f386a6f713a9d09fc120c355cf4f768bbc5d3f` (branch
`go-bootstrap-from-source`, one commit `go: bootstrap from gccgo on linux`)
on NixOS/nixpkgs `49b2b24d39439dc45b1c2051750f6f6855c8eee8`, as `go-bootstrap/target.env` records.

Chain: gccgo 16.2.0 (Go 1.18, from the binary cache, built from source by
Hydra) builds go-bootstrap 1.21.13, which builds 1.23.12, which builds
1.24.13, the `GOROOT_BOOTSTRAP` of `go_1_26` and `go_1_27`.  The chain takes
6 to 7 minutes on `ubuntu-24.04` and `ubuntu-24.04-arm`.

## Runs

- 47925649667, first version (`c8ae5644`): success on both runners.
  `go_1_26` and `go_1_27` are byte-identical to the ones built from the
  binary bootstrap (`diff -r` empty, same `nix store make-content-addressed`
  path).  `go_1_26.tests` and `go_1_27.tests` (skopeo, uplosi, version,
  bin-type), `gojq`, `fzf` and `hello-go` built, with their tests.
- 47930249965, `49f386a6f713a9d09fc120c355cf4f768bbc5d3f` (gccgo from `buildPackages`; before, a cross Go took
  a cross gccgo): native results as above on both runners;
  `pkgsCross.aarch64-multiplatform.go` differs from the one built from the
  binary bootstrap (compare step failed).
- 47935061333, same commit: native rerun, success on both runners.
- 47935061510, cross diff: old and new cross Go each rebuild identically with
  `--check`; their gofmt differs only in the content ID of its Go build ID
  (20 bytes).
- 47939529779, cross diff: the same 20 bytes differ without stripping (gofmt
  has no DWARF) and with the same gcc `-frandom-seed`.
- 47966141660, cross diff (unfinished when this README was written): checks
  that stdenv's `-rpath $out/lib` causes it.  Go hashes the content ID over
  the externally linked file before `patchelf --shrink-rpath` removes that
  rpath, so the content ID depends on `$out`; the run shows the RUNPATH
  before patchelf and compares old and new built with
  `NIX_NO_SELF_RPATH=1`.

## Files

- `.github/workflows/go-bootstrap-from-source.yml`, `go-bootstrap/build.sh`,
  `go-bootstrap/compare.sh`: the native build and comparison
- `.github/workflows/go-bootstrap-cross-diff.yml`, `go-bootstrap/cross-diff.sh`:
  the cross investigation
- `drafts/nixpkgs-pr.md`: pull request draft, not posted
