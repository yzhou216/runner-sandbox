Make three derivations of the minimal-bootstrap chain bit-for-bit reproducible.  A rebuild of every non-fixed-output derivation of `minimal-bootstrap.test` (`nix build --rebuild`) on x86_64-linux and aarch64-linux found differences in these three and in no other.

- `minimal-bootstrap.gcc46-cxx`: libtool 2.2.7a links a convenience library in the order that `find` lists the extracted members, which depends on the file system, so the member order and the symbol table of `libstdc++.a` differed between builders.  Sort the list, as libtool 2.4 does.
- `minimal-bootstrap.python`: the build information holds `__DATE__` and `__TIME__`.  Set `SOURCE_DATE_EPOCH` to 315532800, the value stdenv sets, which GCC 16 uses for both macros.
- `minimal-bootstrap.bash`: `builtins/psize.sh` reads the pipe capacity from a file right after `./psize.aux 2>"$TMPFILE" | sleep 3`.  Bash 2.05b, the build shell, returns from the pipeline when `sleep` exits, so the read can come before `psize.aux` has written and the script prints its fallback, 512, instead of 65536.  The value of `here_document_to_fd` in `bin/bash` then depends on the builder.  Use 65536, the capacity of a Linux pipe with 4 KiB pages, which the probe prints on a builder where it succeeds.

Verification on GitHub-hosted runners, sandbox branch <https://github.com/yzhou216/runner-sandbox/tree/minimal-bootstrap/2026-12-12-reproducibility-fixes>:

- bash: three rebuilds of the fixed derivation (4, 1 and 2 cores, one under 32 busy loops) are identical, and the output equals the unfixed build made on the runner except for the store path hash (run 49045187479).  The unfixed output on cache.nixos.org has `cmp $0x200` there, the fixed and the runner-built one `cmp $0x10000`.  The unmodified `psize.sh` printed 512 in 0 to 35 of 40 runs depending on the runner, with and without load (runs 49044575758 and 49045187446).
- gcc-cxx: the fixed derivation rebuilt on an ext4 and on a tmpfs build directory is identical, with identical `ar t` member lists.  The unfixed derivation differs between the two, 72 differing lines (run 49045187479).
- python: two rebuilds of the fixed derivation with 90 seconds between the builds are identical on x86_64-linux and on aarch64-linux (run 49012559248; the aarch64-linux job applies the Python commit to the aarch64-linux series).  The unfixed build reports `Jan  1 1980, 00:00:00` instead of the build time and differs from the fixed one only in `bin/python3.14`, in 34 bytes, on aarch64-linux.
- all 81 derivations of `minimal-bootstrap.test` that differ from the unfixed tree build and rebuild identically on x86_64-linux (run 49045187567).

Rebuild impact: the `stdenv` closure of x86_64-linux and i686-linux changes (201 of 578 derivations); the `stdenv` closures of aarch64-linux, riscv64-linux, armv7l-linux, powerpc64le-linux, aarch64-darwin and x86_64-freebsd do not change.  This pull request targets `staging`.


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
  - [x] x86_64-linux
  - [ ] aarch64-linux
  - [ ] aarch64-darwin
- Tested, as applicable:
  - [ ] Basic functionality of all binary files, usually in `./result/bin/`.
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
