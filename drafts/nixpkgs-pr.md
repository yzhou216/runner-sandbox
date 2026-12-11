<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft pull request for NixOS/nixpkgs, not opened

Head: yzhou216/nixpkgs `stdenv-freebsd-gnu-config` (c729ec34, one commit on
master a4aa6538).  Base: `master`.

Title:

```
stdenv/freebsd: update gnu-config scripts of autotools packages
```

Body:

````markdown
The GNU/Linux and Darwin stdenvs put updateAutotoolsGnuConfigScriptsHook among their default build inputs; the FreeBSD stdenv did not, so autotools packages ran their own config.guess.  Old ones run /usr/bin/uname, which the build sandbox lacks: GMP 6.1.2 fails with `./configfsf.guess: line 830: /usr/bin/uname: No such file or directory`.

The hook is added to every stage whose previous stage has it, as in the GNU/Linux stdenv: the second stage and the final stdenv.  The second stage's gnu-config is built with `dontPatchShebangs`, as in the GNU/Linux and Darwin bootstrap stages, so that automake and libtool install config.guess with `#! /bin/sh` instead of the bootstrap shell.

Evaluation on x86_64-linux, aarch64-linux, x86_64-darwin and aarch64-darwin gives the same derivations as master for stdenv, hello, gmp, python3 and coreutils.  Only x86_64-freebsd derivations change, from stdenv-freebsd-boot-1 on; stdenv-freebsd-boot-0 and its LLVM stay the same.

Built natively on x86_64-freebsd (FreeBSD 15.0 virtual machine, Nix 2.35.6, `sandbox = true`): the stdenv (210 derivations from the second stage's LLVM and clang on), hello, automake, libtool, expat, libffi and GMP 6.1.2.  GMP 6.1.2 fails on master's stdenv and builds with this change, its log showing `Updating Autotools / GNU config script to a newer upstream version: ./config.guess` and `checking build system type... x86_64-unknown-freebsd15.0`.  No closure holds bootstrap tools, and the config.guess of automake and libtool starts with `#! /bin/sh`.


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
````
