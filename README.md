<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject devShell locale under a non-ASCII checkout path

Engraving of `AbtF/Vocalise1` with `make pieces` in the `nix develop` shell
of MutopiaProject, from a checkout under `$HOME/Música/repo`, before
(master 6cf8b654c6) and after (449d92d4b8) the shell sets `LC_ALL`, with
every locale variable of the runner unset, with `LANG=en_US.UTF-8`, and with
`LANGUAGE=fr` besides.

## Outcome

Run 51814306716 (ubuntu-latest, macos-15, macos-26):

- Master with no locale fails on all three: Guile in the C locale cannot
  open `catalog/schema.scm` under `M??sica`.
- The branch engraves in every case.  It sets `C.UTF-8` on GNU/Linux and
  `en_US.UTF-8` on Darwin.
- With `LANGUAGE=fr`, LilyPond writes French messages under `en_US.UTF-8` on
  every runner, and English ones under `C.UTF-8` on GNU/Linux and Darwin
  alike.

Other findings:

- Nix's glibc loads the host's `en_US.UTF-8` on Ubuntu, since its patch
  falls back to `/usr/lib/locale/locale-archive` (run 51789991163).
- `C.UTF-8` exists on macOS 15 and 26 (runs 51789991163, 51790645309).
  macOS 14 could not be tested: GitHub answers "The configuration
  'macos-14-arm64-us-default' is not supported".
- `setlocale(LC_ALL, "")` in glibc fails as a whole when any category
  cannot load, so `LC_CTYPE=C.UTF-8` alone does not help with an
  unloadable `LANG`.
