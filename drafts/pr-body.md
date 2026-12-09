Make `minimal-bootstrap` build for aarch64-linux and riscv64-linux, and bootstrap the `stdenv` of both from the hex0 seed, as is done for i686-linux and x86_64-linux.  The aarch64-linux bootstrap-files are removed.  The stdenv of x86_64-linux and i686-linux is unchanged: the derivations of `stdenv`, `minimal-bootstrap.test`, `hello` and `pkgsMusl.stdenv` are those of master.

aarch64-linux builds GNU Mes 0.27.1 with the AArch64 port of MesCC from the wip-aarch64 branch of upstream, then TinyCC from the AArch64 branches of tinycc-bootstrappable and TinyCC, and takes GCC 4.7 (the AArch64 backport) as the first GCC, since GCC 4.6 has no AArch64 backend.  riscv64-linux builds Mes with the riscv64 sources, the mes-0.27 branch of tinycc-bootstrappable, and GCC 4.6.4 with Ekaitz Zarraga's RISC-V backport.  Every change that is not needed on another platform is limited to its own platform.

The aarch64-linux part follows the draft #487398 and the Mes and TinyCC branches of Aleksi Hannula.

This changes every derivation of aarch64-linux and riscv64-linux, so it targets staging.

## Things done

- [ ] Fits [CONTRIBUTING.md], [pkgs/README.md], [maintainers/README.md] and other READMEs.
- [ ] Follows the [automation/AI policy].
- Built on platform:
  - [ ] x86_64-linux
  - [x] aarch64-linux
  - [ ] aarch64-darwin
- Tested, as applicable:
  - [x] Basic functionality of all binary files, usually in `./result/bin/`.
  - [ ] Ran `nixpkgs-review` on this PR. See [nixpkgs-review usage].
  - [ ] [Package tests] at `passthru.tests`.
  - [ ] [NixOS tests] in [nixos/tests].
  - [ ] Tests in [lib/tests] or [pkgs/test] for functions and "core" functionality.
- [Nixpkgs Release Notes]
  - [ ] Package update: when the change is major or breaking.
- [NixOS Release Notes]
  - [ ] Module addition: when adding a new NixOS module.
  - [ ] Module update: when the change is significant.

What was tested:

- aarch64-linux, natively on a GitHub `ubuntu-24.04-arm` runner, from the hex0 seed with no cache: `minimal-bootstrap.test`, `stdenv`, `hello`, `pkgsMusl.stdenv` and `pkgsMusl.hello` build; `hello` prints "Hello, world!" on glibc and musl; the closures of `hello`, `stdenv` and `pkgsMusl.stdenv` hold no path of the bootstrap chain.  Run: https://github.com/yzhou216/runner-sandbox/actions/runs/48357355943 (1216 store paths in 3 hours; a second job that started from the cache of an earlier session got the same output path for `hello`).
- riscv64-linux: `stdenv`, `hello`, `pkgsMusl.stdenv` and `minimal-bootstrap.test` evaluate with no reference to bootstrap-files.  The earlier branch of the riscv64-linux part built natively on a RISE runner through `minimal-bootstrap.test`, with derivations equivalent to these; the native build of the riscv64-linux `stdenv` is not finished, so that part is untested.
- x86_64-linux and i686-linux: `stdenv`, `minimal-bootstrap.test`, `hello` and `pkgsMusl.stdenv` have the same derivations as master.
- Every commit of the series evaluates `stdenv` and `minimal-bootstrap.test` for x86_64-linux, aarch64-linux and riscv64-linux.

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
