<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# rustc 1.91 to 1.100 bootstrapped from mrustc in Nixpkgs, one job per release, with diverse double compilation

yzhou216/nixpkgs branch `rust-bootstrap-mrustc` (NixOS/nixpkgs#72606) builds
rustc from source instead of from upstream's binaries on
x86_64-unknown-linux-gnu.  `mrustc-bootstrap`, which cache.nixos.org has,
is rustc 1.90.0 built by mrustc; `rustBootstrapChain` builds each release
from 1.91.1 to 1.100.0 with the one before it, each a single call of
`rust/rustc.nix` with the new `forBootstrap` option (rustc, rustdoc and cargo
for the host, stage 2, no documentation, no other targets), all with LLVM 21.
`rust/bootstrap.nix` then hands the chain's toolchain of the same release to
`rust_1_99` and `rust_1_100` in place of upstream's binary.  All runs build
Nixpkgs commit `3d590489ea0b` of that branch, except the first two, which
build `75d754435bfd`, before the fix for `CARGO_HOME`.

## Workflows

- `.github/workflows/rust-bootstrap-mrustc-chain.yml`: one job per release
  (`rust-bootstrap-mrustc-step.yml`), each restoring the closure of the one
  before from its artifact `nix-<attr>`, building one attribute of
  `rust-bootstrap/default.nix` (`rust-bootstrap/step.sh`) and saving its own
  closure.  `rust-bootstrap/target.env` names the Nixpkgs commit (`REV`)
  and earlier runs whose artifacts a step reuses when its outputs match
  (`FROM`).  After the chain, a job builds Nixpkgs' rustc 1.100.0 with the
  chain's 1.100.0, the next compares it with the same rustc built with
  upstream's binary 1.100.0, which cache.nixos.org has
  (`rust-bootstrap/compare.sh`), and the last builds cargo 1.100.0 of the
  branch.  The artifact `logs-compare-rustc_1_100_source` holds the
  comparison: `different-files.txt` and diffoscope reports of the first few
  files that differ.
- `.github/workflows/rust-bootstrap-mrustc-ddc.yml`: the same comparison one
  step into the chain, for rustc 1.92.0 of `rustBootstrapChain`, built with
  the chain's 1.91.1 (from a chain run's artifact) and with upstream's
  binary 1.91.1 (`rust-bootstrap-ddc/`).
- `.github/workflows/rust-bootstrap-mrustc-probe.yml`: builds every
  release of the chain after 1.91 at once, each with upstream's binary of the
  release before (`rust-bootstrap-probe/probe.nix`), to try the recipes
  without waiting for the chain.  Its jobs end red after a successful build,
  because the final `ls` takes the last output in the order of
  `nix-store -q --outputs`, which is not `out`; the line
  `rust_1_NN: built in N minutes` in the log is what counts.

All jobs run on `ubuntu-24.04` (4 vCPUs, 16 GiB) with
`wimpysworld/nothing-but-nix` v12 and `cachix/install-nix-action` v32.1.0.
Each pushed change to the chain's files cancels the running chain; the next
run reuses the steps already built through `FROM`.

## Findings

- mrustc-bootstrap's rustc and cargo 1.90.0 build rustc 1.91.1 with the
  Nixpkgs recipe, without changes: 42 minutes of `x.py` on 4 vCPUs (run
  47868507956).  The chain's 1.91.1 builds 1.92.0 in 42 minutes too (run
  47878954466), and the releases after it 30 to 45 minutes (run 47890093359).
  Upstream's binaries, which are optimized with PGO and link their own LLVM,
  build the same recipes in 26 to 40 minutes (run 47875998134).
- An unwrapped toolchain as stage 0 breaks `generate-copyright` in
  `x.py install`: the setup hook of `rust/rustc.nix` and `rust/binary.nix`
  sets `CARGO_HOME=$TMPDIR`, which holds the source tree, and the tool takes
  every crate under `CARGO_HOME` for a third-party one, so it looks for
  `vendor/alloc-0.0.0` (run 47869367832).  Nixpkgs passes the wrapped
  binary, which has no setup hook, so the chain passes `wrapRustc` of each
  toolchain to the next, as `rust/bootstrap.nix` does.
- `nix copy --all` from a `file://` binary cache copies paths in no
  particular order and fails on the first whose references are missing,
  here glibc (run 47868507956, job `rust_1_92`).  Copying the recorded
  output paths copies their closures in order.
- `nix-store -q --outputs` lists outputs by store path, not by name, so the
  comparison pairs the outputs of the two builds by name.
- `actions/download-artifact` with a `pattern` that matches one artifact
  unpacks it into `path` itself, and several into directories of their
  names (run 47888891711, job `rust_1_92`), so the step looks for the tars.
- Diverse double compilation one step in: rustc 1.92.0 of the chain, whose
  stage 0 descends from mrustc, and the same recipe built with
  upstream's binary 1.91.1 have the same NAR in each output once the hash
  parts of their own store paths are swapped (run 47891401325).

## Runs

| Run | Workflow | Outcome |
| --- | --- | --- |
| 47868507956 | chain | `rust_1_91` built from mrustc-bootstrap; `rust_1_92` failed on `nix copy --all` |
| 47869367832 | probe | 1.92, 1.96, 1.99 and 1.100 failed in `generate-copyright` (`CARGO_HOME`); cancelled |
| 47875998134 | probe | all nine releases built with the wrapped binaries, in 26 to 40 minutes |
| 47878356787 | chain | cancelled by the next push |
| 47878954466 | chain | `rust_1_91` reused, `rust_1_92` built from the chain's 1.91.1; cancelled by a push after it |
| 47888891711 | chain | `rust_1_92` failed to find the closure of `rust_1_91` |
| 47890093359 | chain | `rust_1_91` and `rust_1_92` reused, `rust_1_93` to `rust_1_97` built, each from the chain's release before (45, 43, 30, 30 and 32 minutes); left running at 21:35 UTC in `rust_1_98`, to go on to `rust_1_100`, `rustc_1_100_source`, `compare` and `cargo_1_100_source` |
| 47891401325 | ddc | rustc 1.92.0 built with upstream's 1.91.1 (39 minutes) identical to the chain's in all three outputs, `out`, `doc` and `man`, after rewriting the hash parts |
