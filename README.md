<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: share the common packages of NixOS and Darwin

This branch tests one commit on top of the integrated refactor series
(`flake-check/base.patch`, which ends at 972d323):

- e7028d2 `systems: share the common packages of nixos and darwin`

The NixOS `systems/nixos/commons.nix` and the Darwin
`systems/darwin/default.nix` both listed readline, tree, zstd, skim,
ffmpeg, wget, sshfs, dumbpipe, miniserve, aspell, aspellDicts.en, and
nixos-anywhere.  The commit moves the twelve into a new
`systems/tools.nix`, which `systems/shared.nix` imports, and leaves
tectonic and texlab per platform.

`flake-check/targets` gains `checks.aarch64-darwin.iris` and
`checks.aarch64-darwin.lexi`, which evaluate the Darwin systems on
GNU/Linux, where the job runs `nix-diff`.  They evaluate to the same
derivations as `darwinConfigurations.*.system` on macOS.

## Runs

| Run | What it tests | Outcome |
| --- | --- | --- |
| 46191955130 | The commit, first message | galago and router toplevel changed, both diskoScripts, bcachefs-iso, and the ISO same, openwrt fails in both as on the base; iris and lexi changed on macOS |
| 46192420111 | Same, with the Darwin checks added to the targets | Same, and the Darwin checks on GNU/Linux match the macOS derivations |
| 46192846561 | The final commit, e7028d2 | Same as above; nixfmt and deadnix clean, statix 21 lines in both trees |

## Derivation changes

In every `nix-diff`, the only derivations whose environment differs are
the buildEnv derivations `system-path` and, on Darwin,
`system-applications`; everything else above them changes only through
their hashes.  In each, `chosenOutputs` holds the same entries before and
after (305 on galago, 244 on router, 102 on iris and lexi), in a
different order:

- galago and router: nixos-anywhere moves one place, from after
  linux-manual to before it.  nixos-anywhere ships only `bin/` and
  linux-manual only `share/man/man9`, so no file changes hands.
- iris and lexi: the twelve tools move from after darwin-uninstaller,
  darwin-version, darwin-rebuild, darwin-option, coreutils,
  emacs-macport, alacritty-graphics, and JankyBorders to before them.

buildEnv uses the order only to choose between files at the same path,
so the installed trees stay the same.

The evaluation messages that differ between the trees are noise: a busy
SQLite database warning on macOS, and the hash mismatch of the OpenWrt
image builder naming a different file of the package feed in each tree.
