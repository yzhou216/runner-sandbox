<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft pull request for NixOS/nixpkgs, not opened

Head: yzhou216/nixpkgs `stdenv-freebsd-gnu-config` (fc884fae, one commit on
master 378988ac).
Base: `staging` (it rebuilds every x86_64-freebsd package; nothing else
changes).  Rebase onto staging before opening.  The body is the template
with boxes ticked; the `x86_64-freebsd` line is an added entry, for the native
build of the stdenv and the attributes in README.md (runs 48029234676 and
48061597779).  `Follows the automation/AI policy` is ticked; whether the
commit needs an `Assisted-by:` trailer is left to the author.

Title:

```
stdenv/freebsd: update gnu-config scripts of autotools packages
```

Optional summary, to go above the template's first comment if wanted:

```
The GNU/Linux and Darwin stdenvs put updateAutotoolsGnuConfigScriptsHook among their default build inputs; the FreeBSD stdenv did not, so every autotools package ran its own config.guess.  Old ones run /usr/bin/uname, which the build sandbox lacks, or probe the CPU: GMP 6.1.2 fails with `./configfsf.guess: line 830: /usr/bin/uname: No such file or directory`.  The hook goes into every stage whose previous stage has it, as in the GNU/Linux stdenv, that is the second stage and the final stdenv.  The second stage's gnu-config keeps its `#! /bin/sh`, as gnu-config does in the GNU/Linux and Darwin bootstrap stages (dontPatchShebangs), so that packages that install config.guess, such as automake and libtool, do not reference the bootstrap shell.

Only x86_64-freebsd derivations change: stdenv, hello, gmp, openssl, automake, libtool, python3 and coreutils evaluate to the same derivations on x86_64-linux, aarch64-linux and aarch64-darwin, as do pkgsCross.x86_64-freebsd.{stdenv,hello,gmp}.  The first FreeBSD stage (stdenv-freebsd-boot-0 and its LLVM) stays the same.
```

Body:

```markdown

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
  - [x] x86_64-freebsd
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
```
