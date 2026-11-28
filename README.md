<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: nixpkgs.hostPlatform instead of the legacy system argument

This branch tests one commit of [yzhou216/flake](https://github.com/yzhou216/flake)
on top of the integrated refactor series, which `flake-check/base.patch`
applies to master at 1dd2043 in both trees and which ends at
972d3236c9822c0762872e54625dc0a4cf03b36e (`flake-check/patch-from`).

```
74a147a flake: set nixpkgs.hostPlatform instead of the legacy system argument
```

The commit stops passing `system` to `nixosSystem` and `darwinSystem`,
which turn it into `nixpkgs.system` at `mkDefault` priority, a legacy input
in Nixpkgs and a backwards compatibility shim in nix-darwin.  `mkNixos`
drops it, since the facter module already sets `nixpkgs.hostPlatform` from
the hardware report of galago and router, and NixOS ignores
`nixpkgs.system` once `nixpkgs.hostPlatform` is set.  `mkDarwin` and
bcachefs-iso set `nixpkgs.hostPlatform` to the same platforms instead.

`flake-check/targets` gains the `vmWithDisko` image VMs of galago and
router, whose disko image builder sets `nixpkgs.hostPlatform` in a nested
configuration, to show that it still evaluates alike.

## Results

| Run | Outcome |
| --- | --- |
| 46192107071 | Every derivation is the same on GNU/Linux (galago and router toplevel, diskoScript, and vmWithDisko; bcachefs-iso toplevel and `packages.x86_64-linux.bcachefs-iso`) and on macOS (iris and lexi).  `packages.x86_64-linux.openwrt` fails in both trees at the known hash mismatch of the OpenWrt package index.  No evaluation message appears on only one side; nixfmt and deadnix find nothing, and statix prints 21 lines in both |
