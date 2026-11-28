<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: drop the unused emacs-unstable override

This branch tests one commit on top of the integrated refactor series of
[yzhou216/flake](https://github.com/yzhou216/flake), which ends at
972d323 and goes into both trees through `flake-check/base.patch`.
`flake-check/flake.patch` holds only the commit under test:

- 9e9a950 emacs: drop the unused emacs-unstable override

The commit deletes the `emacs-unstable` override from the overlay in
`systems/nixos/emacs.nix` and renames the overlay's then unused `final`
argument to `_`.  Nothing in the flake evaluates `emacs-unstable`: galago
runs `emacs-git`, router keeps the default `pkgs.emacs` of
`services.emacs`, and the Macs run `emacs-macport` without this overlay.
emacs-overlay derives its other `emacs-unstable` variants from its own
let bindings, so the override reached no package, and every derivation
should stay the same.

## Runs

| Run | Outcome |
| --- | --- |
| 46191898166 | `[no-darwin]`, since the Macs do not import `systems/nixos/emacs.nix`: every GNU/Linux target has the same derivation in base and candidate; `packages.x86_64-linux.openwrt` fails in both at the known hash mismatch of the OpenWrt package index.  nixfmt and deadnix print nothing on either side; statix prints 21 lines on both |

## Use

Branch off this branch, commit changes in a clone of the flake on top of
972d323, and from a clone of this repository run:

```sh
flake-check/submit.sh <flake clone> "flake-check: <what the run tests>"
flake-check/wait.sh <run id>    # again until it prints the results
```
