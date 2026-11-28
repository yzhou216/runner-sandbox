<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: pop the output directory argument of the t3code theme export

This branch tests one fix on top of the integrated refactor series
(`refactor/integration`, ending at 972d323), which `flake-check/base.patch`
applies to both trees.  `flake-check/flake.patch` holds only the fix:

- 0901cfa `t3code: consume the output directory argument of the theme export`

`systems/nixos/t3code-themes.el` read the output directory with
`(car command-line-args-left)` and left it on the command line, so after
the script had loaded, Emacs visited `$out` as a file and opened a dired
buffer on it during the build of `t3code-modus-themes`.  The fix uses
`(pop command-line-args-left)`.

## Runs

| Run | Outcome |
| --- | --- |
| 46191877948 | `[no-darwin]`, since the module is NixOS only.  `nixosConfigurations.galago` and `nixosConfigurations.router` toplevel change; every other target stays the same, and `packages.x86_64-linux.openwrt` fails in both trees, as on the base.  nix-diff shows, for both systems, only the input source `t3code-themes.el` of `t3code-modus-themes` differing in `(car` versus `(pop`, propagated through `t3code-install-themes`, `unit-t3code.service`, `system-units`, `etc`, and `activate`.  nixfmt and deadnix report nothing; statix prints 21 lines in both trees |
