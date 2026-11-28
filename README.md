<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake-check: stop the polkit agent with the graphical session

This branch tests one commit of
[yzhou216/flake](https://github.com/yzhou216/flake) on top of the
integrated refactor series, which `flake-check/base.patch` applies to both
trees and which ends at 972d323 (`flake-check/patch-from`).  The harness
itself is described on the branch `flake/2026-11-28-refactor-fixes-base`.

The commit under test, `graphic: stop the polkit agent with the graphical
session`, replaces `wants` with `partOf` on
`systemd.user.services.polkit-gnome-authentication-agent-1` in
`systems/nixos/graphic.nix`.  UWSM ends a session by stopping
`graphical-session.target` and its own slices, and the agent was in
neither, so it kept running after logout; when GTK then exited on the lost
Wayland connection, `Restart=on-failure` started it again and its `Wants=`
pulled `graphical-session.target` back up.  With `PartOf=`, stopping the
session stops the agent, as systemd.special(7) asks and as the nm-applet
module of nixpkgs does.

## Runs

| Run | Outcome |
| --- | --- |
| 46191976373 | `[no-darwin]`, since only galago imports `graphic.nix`.  `nixosConfigurations.galago.config.system.build.toplevel` changes, and nix-diff traces it to `unit-polkit-gnome-authentication-agent-1.service` alone, whose unit text has `PartOf=graphical-session.target` in place of `Wants=graphical-session.target`.  Every other target stays the same; `packages.x86_64-linux.openwrt` fails in both trees at the known hash mismatch of the OpenWrt package index.  nixfmt and deadnix print nothing, and statix prints the same 21 lines in both |
