<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Title: sbcl: bootstrap with ecl on i686-linux

SBCL on i686-linux is bootstrapped from the SBCL 1.2.7 binary from SourceForge.  This builds it with ECL instead, as on x86_64-linux, aarch64-linux and aarch64-darwin, and as the comment above `bootstrapBinaries` asks.  Two fixes come first:

- `pkgsi686Linux.sbcl` did not build at all, with either bootstrap: `markRegionGC` follows `threadSupport`, which is true on i686, but SBCL supports the mark-region GC only on x86-64 and arm64, so the build stopped with "mark-region is not supported on selected architecture".
- ECL's compiler inlines `(expt 2 n)` as a fixnum for n up to 29, but fixnums stop at 2^29 - 1 on 32-bit platforms, so `(expt 2 29)` comes out as -2^29.  SBCL's cross-compiler wraps `expt` in an inline function, which reaches that expansion, and genesis stopped with "Space bounds look bad: DYNAMIC = 9000000..-17000000".  The patch lowers the bound to 28.  It applies only on 32-bit platforms, so ECL and SBCL do not rebuild elsewhere.  Upstream ECL still has the bug (develop, 2026-10-30).

No rebuilds on x86_64-linux, aarch64-linux, aarch64-darwin or x86_64-freebsd: their `sbcl`, `sbcl_2_4_6`, `sbcl_2_6_8` and `ecl` derivations are unchanged.

`sbcl`, `sbcl_2_6_8` and `sbcl_2_4_6` for i686-linux build with ECL and pass their checks, and `sbcl.tests` (iolib, stumpwm), alexandria, cl-ppcre and cffi build with the new `sbcl`.  The other entries stay: armv7l-linux and armv6l-linux are not tested here, and x86_64-freebsd and x86_64-solaris have no test machine.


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

- [ ] Fits [CONTRIBUTING.md], [pkgs/README.md], [maintainers/README.md] and other READMEs.
- [ ] Follows the [automation/AI policy].
- Built on platform:
  - [ ] x86_64-linux
  - [ ] aarch64-linux
  - [ ] aarch64-darwin
  - [x] i686-linux
- Tested, as applicable:
  - [x] Basic functionality of all binary files, usually in `./result/bin/`.
  - [ ] Ran `nixpkgs-review` on this PR. See [nixpkgs-review usage].
  - [x] [Package tests] at `passthru.tests`.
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
