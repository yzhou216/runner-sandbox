<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fix: darwin_setup.sh runs the locked darwin-rebuild

This branch tests one commit of the flake on top of the integrated refactor
series, which ends at 972d3236c9822c0762872e54625dc0a4cf03b36e and goes into
both trees through `flake-check/base.patch`.  `flake-check/flake.patch` holds
only the commit below.

- `00bdd51 scripts: run the locked darwin-rebuild in darwin_setup.sh`

`scripts/darwin_setup.sh` bootstrapped nix-darwin with `nix run nix-darwin`,
which the global flake registry resolves to the master branch of
github:nix-darwin/nix-darwin instead of the darwin input that `flake.lock`
pins.  The commit runs
`nix run --extra-experimental-features "nix-command flakes" --inputs-from . darwin#darwin-rebuild`
instead, which resolves the darwin input to its locked revision.

No Nix file reads the script, so every derivation must stay the same, and the
run skips the macOS job with `[no-darwin]`.

## Runs

| Run | Outcome |
| --- | --- |
| 46191971393 | Every GNU/Linux target is the same in base and candidate; `packages.x86_64-linux.openwrt` fails in both at the known hash mismatch of the OpenWrt package index.  No evaluation message appears on one side only.  nixfmt and deadnix find nothing in either tree, and statix prints 21 lines in each |

The script itself is not evaluated by the harness; it should be tried once on
a Mac before it is merged.
