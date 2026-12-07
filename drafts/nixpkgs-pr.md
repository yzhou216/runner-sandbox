<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0

Draft description for a Nixpkgs pull request of yzhou216/nixpkgs branch
rust-bootstrap-mrustc, not posted.  Title: "rust: bootstrap from source on
x86_64-linux".  Target: staging (rust_1_99 is the default rust).
-->

Bootstraps rustc from source on x86_64-unknown-linux-gnu instead of from upstream's binaries (#72606).  `mrustc-bootstrap`, which Hydra already builds, is rustc 1.90.0 built by mrustc.  `rustBootstrapChain` builds each release from 1.91.1 to 1.100.0 with the one before it, as upstream builds each release with the previous one, and `rust/bootstrap.nix` hands the chain's toolchain of the same release to `rust_1_99` and `rust_1_100` in place of upstream's binary.  Other platforms keep the binaries.

Each release of the chain is one call of `rust/rustc.nix` with the new `forBootstrap` option: rustc, rustdoc and cargo for the host, without documentation or other targets.  On a 4-vCPU GitHub runner a release takes about 42 minutes, against 26 to 40 with upstream's binary of the release before.  All releases use LLVM 21, the only version all of them support.  A new release adds one entry to the list in `rust/bootstrap-chain.nix`.

Diverse double compilation: rustc 1.92.0 of the chain, built with the chain's 1.91.1, is bit for bit identical to the one built with upstream's binary 1.91.1, and rustc 1.100.0 built with the chain's 1.100.0 DDC_1_100 the rustc 1.100.0 that Hydra built with upstream's binary.

## Things done

- [x] Fits [CONTRIBUTING.md], [pkgs/README.md], [maintainers/README.md] and other READMEs.
- [ ] Follows the [automation/AI policy].
- Built on platform:
  - [x] x86_64-linux
  - [ ] aarch64-linux
  - [ ] aarch64-darwin
- Tested, as applicable:
  - [ ] Basic functionality of all binary files, usually in `./result/bin/`.
  - [ ] Ran `nixpkgs-review` on this PR. See [nixpkgs-review usage].
  - [ ] [Package tests] at `passthru.tests`.
  - [ ] [NixOS tests] in [nixos/tests].
  - [ ] Tests in [lib/tests] or [pkgs/test] for functions and "core" functionality.
- [Nixpkgs Release Notes]
  - [ ] Package update: when the change is major or breaking.
- [NixOS Release Notes]
  - [ ] Module addition: when adding a new NixOS module.
  - [ ] Module update: when the change is significant.

[Package tests]: https://github.com/NixOS/nixpkgs/blob/master/pkgs/README.md#package-tests
[NixOS tests]: https://nixos.org/manual/nixos/unstable/index.html#sec-nixos-tests
[nixpkgs-review usage]: https://github.com/Mic92/nixpkgs-review#usage

[CONTRIBUTING.md]: https://github.com/NixOS/nixpkgs/blob/master/CONTRIBUTING.md
[automation/AI policy]: https://github.com/NixOS/nixpkgs/blob/master/CONTRIBUTING.md#automationai-policy
[lib/tests]: https://github.com/NixOS/nixpkgs/blob/master/lib/tests
[maintainers/README.md]: https://github.com/NixOS/nixpkgs/blob/master/maintainers/README.md
[nixos/tests]: https://github.com/NixOS/nixpkgs/blob/master/nixos/tests
[pkgs/README.md]: https://github.com/NixOS/nixpkgs/blob/master/pkgs/README.md
[pkgs/test]: https://github.com/NixOS/nixpkgs/blob/master/pkgs/test
[Nixpkgs Release Notes]: https://github.com/NixOS/nixpkgs/blob/master/doc/release-notes
[NixOS Release Notes]: https://github.com/NixOS/nixpkgs/blob/master/nixos/doc/manual/release-notes
