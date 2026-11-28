<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: name the expected facter report path

This branch tests one commit on top of the integrated refactor series
(`refactor/integration`, ending at 972d323, carried in
`flake-check/base.patch`):

- a3bd3d4 `flake: name the expected facter report path`

When `machines/nixos/facter/<name>.json` is missing from the flake source,
the throw in `mkNixos` told the user to generate `./facter.json`, a file the
flake never reads.  The commit puts the real path into the message, both
as the missing file and in the nixos-anywhere command, and says to `git add`
the report.  A flake sees only the files that git tracks, so the throw also
fires for a report that exists but is untracked.

## Runs

| Run | What it tests | Outcome |
| --- | --- | --- |
| 46191916969 | Throwaway: the fix plus a commit that removes `machines/nixos/facter/router.json` (not part of the series) `[no-darwin]` | Both router targets fail in the candidate with `machines/nixos/facter/router.json is missing from the flake source; run nixos-anywhere with ``--generate-hardware-config nixos-facter machines/nixos/facter/router.json`` and ``git add`` the report`; every other target is the same |
| 46192187915 | Final: exactly a3bd3d4 `[no-darwin]` | Every derivation is the same on GNU/Linux; `packages.x86_64-linux.openwrt` fails in both trees, as on the base; nixfmt and deadnix report nothing, statix the same 21 lines in both |

The macOS job is skipped, since the change touches only `mkNixos`, which
the Darwin configurations do not evaluate.
