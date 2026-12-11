<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Title: haskell.compiler.ghc948: bootstrap from ghc902Bootstrap where available

Part of https://github.com/NixOS/nixpkgs/issues/503150

Stacked on https://github.com/NixOS/nixpkgs/pull/599909, so only the last commit is new

`haskell.compiler.ghc948` takes `haskell.packages.ghc902Bootstrap` as `bootPkgs` when `lib.meta.availableOn stdenv.buildPlatform bb.compiler.ghc902Bootstrap`, and `ghc902Binary` otherwise.  `ghc902Bootstrap` is available on x86_64-linux without musl, so `ghc948` on that platform is built from source with no GHC binary in its closure.  The derivation for every other platform is unchanged: aarch64-linux, i686-linux and aarch64-darwin evaluate to the same `.drv` paths as before, and so do `ghc967` and `ghc984` there.  On x86_64-linux the evaluated `.drv` paths change for `ghc948`, `ghc967` and their aliases `ghc94` and `ghc96`, and for the `haskell.packages` sets of the same names, because `ghc967` is built by `ghc948`.  `ghc984` and newer are unchanged.  Cross compilers built on x86_64-linux use the same `bootPkgs` selection.

Tested on x86_64-linux in GitHub Actions with the Nix sandbox on:

- `ghc948` with `bootPkgs = haskell.packages.ghc902Bootstrap` built after the chain from 6.2.2 to 9.0.2: 53 minutes (https://github.com/yzhou216/runner-sandbox/actions/runs/48306480423).  The derivation is the one `haskell.compiler.ghc948` evaluates to at this commit.
- `haskell.packages.ghc948.hello`, `zlib`, `file-embed`, `unix-time` and `aeson`, with their dependencies, 100 derivations including the test program, built with 62 test suites passing, in 26 minutes of build time in total.  A program using Template Haskell, a C source file and a foreign import of libm compiles and runs with `ghc`, `ghc -threaded` and `ghc -dynamic` (https://github.com/yzhou216/runner-sandbox/actions/runs/48674667374).

Build times of the chain on one ubuntu-24.04 runner with 4 cores (run 48306480423, each time is the interval between the start of the derivation and the start of its first dependent):

| Derivation | Time |
| --- | --- |
| `ghc-6.2.2-stage2-hc` | 2 h 36 min |
| `ghc-9.4.8` | 53 min |
| `ghc-6.10.4` | 47 min |
| `ghc-6.2.2-base` | 34 min |
| `ghc-6.12.3` | 29 min |
| `ghc-8.8.4` | 27 min |
| `ghc-6.6` | 25 min |
| `ghc-9.0.2` | 25 min |
| `ghc-8.4.4` | 24 min |
| `ghc-6.2.2` | 23 min |
| `ghc-7.8.4` | 22 min |
| `ghc-8.0.2` | 16 min |
| `ghc-7.4.2` | 15 min |

The chain from 6.2.2 to 9.0.2 takes about 7 h 50 min, and `ghc948` 53 min after it.


<!--
^ Please summarise the changes you have done and explain why they are necessary here ^

For package updates please link to a changelog or describe changes, this helps your fellow maintainers discover breaking updates.
For new packages please briefly describe the package or provide a link to its homepage.
-->

## Things done

<!--
Please check what applies. Note that these are not hard requirements but merely serve as information for reviewers.

Entries that cannot apply to your change may be left unchecked or removed if your summary reads better without them, for example NixOS tests when the change does not touch NixOS.
You are welcome and encouraged to add new entries if they are relevant to your change, e.g. stdenv or specific subsystems testing instructions.
Please keep the section headings and do not remove the template as a whole, even when nothing is checked.
-->

- [x] Fits [CONTRIBUTING.md], [pkgs/README.md], [maintainers/README.md] and other READMEs.
- [x] Follows the [automation/AI policy].
- Built on platform:
  - [ ] x86_64-linux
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
