<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Hugs and MicroHs FreeBSD fixes tested at upstream HEAD before sending them upstream

Two fixes that the Nixpkgs GHC bootstrap chain (NixOS/nixpkgs#599558) carries
as patches, tested on FreeBSD 15.1-RELEASE-p6 amd64 (vmactions/freebsd-vm on
ubuntu-24.04, base clang 19.1.7) at the upstream commits of 2026-12-11.

## Hugs (augustss/hugs98-plus-Sep2006 c447d1c)

`bash tools/ci/build.sh`, the project's CI build, with `gmake` as `make`:

| Tree | Result | Run |
| --- | --- | --- |
| c447d1c | fails: `HsBase.h:154:12: error: conflicting types for 'execvpe'` against FreeBSD's `unistd.h` | 48879410147 |
| c447d1c + Nixpkgs `execvpe.patch` | fails: hsc2hs says "Can't find gcc", check.py reports base, network and unix missing | 48879410147 |
| fork branch `freebsd-build` 7e0f6be (rename + hsc2hs runs `cc`) | passes, cpphs fixtures and installed-copy check included | 48889075879 |
| same, Ubuntu 24.04 with `CC=gcc-14` | passes | 48889075879 |

Sent as augustss/hugs98-plus-Sep2006#1.  MSYS2's `mingw-w64-i686-gcc`, used
by the project's Windows job, ships `cc.exe`.

## MicroHs (augustss/MicroHs d9029a6a)

`gmake bin/mhs`, then a hello world compiled and run from another directory
with `bin/mhs` started by its full path, from `PATH`, and through a symlink
(run 48884061139):

| Tree | full path | `PATH` | symlink |
| --- | --- | --- | --- |
| d9029a6a | ok | `Module not found: Prelude` | `Module not found: Prelude` |
| d9029a6a + `freebsd-executable-path.patch` | ok | ok | ok |

Sent as augustss/MicroHs#589 (fork branch `freebsd-executable-path`,
dbbf0f23).

## Workflows

- `upstream-patches-hugs-microhs-freebsd.yml` (removed in 0041d7c): run
  48879410147, both projects with and without the Nixpkgs patches.  Its
  MicroHs jobs failed because the test file `Hello.hs` had no
  `module Hello` header, so even the full-path case failed.
- `upstream-patches-microhs-freebsd.yml`: run 48884061139, MicroHs again with
  a `Hello` module.
- `upstream-patches-hugs-freebsd.yml`: run 48889075879, the Hugs fork branch.
