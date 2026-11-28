<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: drop the archived homebrew-bundle tap

This branch tests one commit for
[yzhou216/flake](https://github.com/yzhou216/flake) on top of the
integrated refactor series, which `flake-check/base.patch` applies to both
trees (master 1dd2043 plus the series up to 972d323):

- a2db291 `darwin: drop the archived homebrew-bundle tap` removes the
  `homebrew-bundle` flake input, its `"homebrew/homebrew-bundle"` entry in
  the `nix-homebrew.taps` of `mkDarwin`, and its node and root input in
  `flake.lock`.

Homebrew/homebrew-bundle is archived and holds only a README at the locked
revision.  The Homebrew that nix-homebrew pins, 7.0.15, ships `brew bundle`
as a built-in command and lists `bundle` among its deprecated official
taps, so `brew doctor` warns about the tap, and `mutableTaps = false` keeps
it from being untapped.

`flake-check/targets` gained `checks.aarch64-darwin.iris` and
`checks.aarch64-darwin.lexi`, which are the same derivations as the Darwin
configurations, so that the GNU/Linux job evaluates them too and prints
their `nix-diff`.

## Results

| Run | Outcome |
| --- | --- |
| 46191957666 | On GNU/Linux, every NixOS target and `bcachefs-iso` stays the same, and `packages.x86_64-linux.openwrt` fails in both trees, as on the base.  `darwinConfigurations.iris.system` and `darwinConfigurations.lexi.system` change on macOS, and their `checks.aarch64-darwin` twins change identically on GNU/Linux.  The `nix-diff` of both shows only `taps-env` losing its `cp -RH <source> "$out/homebrew/homebrew-bundle"` line and the source input, which changes `setup-homebrew` and the system derivation that use it.  `nix flake lock` leaves the edited `flake.lock` as it is.  Evaluation messages are the same in both trees; nixfmt and deadnix find nothing, and statix prints 21 lines in both trees |

Not tested here: activation on a Mac.  After `darwin-rebuild switch`,
`brew bundle` during activation should still work, and `brew doctor`
should no longer list Homebrew/homebrew-bundle.
