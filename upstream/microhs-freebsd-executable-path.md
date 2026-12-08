<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Draft: MicroHs pull request

Not filed.  For https://github.com/augustss/MicroHs, as a pull request with
the patch of yzhou216/nixpkgs branch `microhs-freebsd-executable-path`
(`pkgs/development/compilers/microhs/patches/freebsd-executable-path.patch`),
which applies to `src/runtime/unix/extra.c` of v0.16.8.0 and of master as of
2026-12-05 (48c853a537).

## Title

Runtime: implement get_executable_path on FreeBSD

## Body

`get_executable_path()` handles Linux and macOS and returns NULL elsewhere,
so on FreeBSD `MicroHs.Compile` falls back to `getProgName`.  An installation
whose `bin/mhs` is a symlink to `lib/mcabal/bin/mhs`, as Nixpkgs installs it,
then looks for its packages next to the symlink and finds no Prelude:

```
Warning: cannot find config file: /nix/store/...-microhs-0.16.8.0/bin/../mhs-0.16.8.0/packages/mhs-0.16.8.0/data/mhs.conf

/nix/store/...-microhs-0.16.8.0/bin/mhs: uncaught exception: error: no location: Module not found: Prelude
search path=[".","/build/cpphs-hugs/src"]
package path=["/nix/store/...-microhs-0.16.8.0/bin/../mhs-0.16.8.0"]
```

On FreeBSD the kernel passes the path the program was started by in the
auxiliary vector (`AT_EXECPATH`, the same entry rtld uses for `$ORIGIN`), and
`elf_aux_info(3)` reads it.  `realpath()` then resolves the symlinks, as the
Linux and macOS branches do.

Tested on FreeBSD 15.0 (amd64), where `mhs` started through the symlink finds
its Prelude again.
