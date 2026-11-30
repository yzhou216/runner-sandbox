<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# geoclue2 of nixpkgs with wrapGAppsNoGuiHook: closures, NixOS tests, rebuilds

Tests two changes to `pkgs/by-name/ge/geoclue2/package.nix` of nixpkgs at
e713fda (nixos-unstable on 2026-11-29; the file is the same on master
0bdcb2d and staging f87d8b0):

- `conditional`: `wrapGAppsNoGuiHook` when `withDemoAgent` is false, and
  `wrapGAppsHook3` when it is true.
- `nogui`: `wrapGAppsNoGuiHook` always.

`.github/workflows/nixpkgs-geoclue2-nogui.yml` runs:

- `geoclue` (`geoclue2/run.sh`), for `base`, `conditional`, and `nogui`, on
  `ubuntu-latest` with KVM: closures of `geoclue2` and
  `geoclue2-with-demo-agent`, of four minimal systems running
  automatic-timezoned (`geoclue2/tests.nix`), the NixOS test of those
  systems, and `nixosTests.geoclue2`.
- `platforms` (`geoclue2/platform.sh`): the `nogui` builds on
  aarch64-linux and aarch64-darwin.
- `rebuilds` and `compare` (`geoclue2/rebuilds.sh`): `eval.singleSystem`,
  `eval.diff`, `eval.combine`, and `eval.compare` of `ci/` in nixpkgs, as
  its eval workflow runs them, for x86_64-linux, aarch64-linux, and
  aarch64-darwin.
- `machines` (`geoclue2/machines.sh`): galago and router of
  gitlab.com/yiyuz/flake at 3141a24, evaluated with `--impure`; which of
  their derivations depend on geoclue2, and what candidate router
  configurations (`geoclue2/machines.nix`, through `extendModules`) add and
  run.

## Runs

| Run | Commit | Outcome |
| --- | --- | --- |
| 46340153844 | 709d984 | `rebuilds`, `compare`, and `machines` green; `geoclue` failed on the deprecated `copy_from_vm` and a missing `fsType` |
| 46341296725 | d61160f | Closures recorded; the test failed alike on all three variants: timedated refused `SetTimezone`, because NixOS leaves polkit off by default |
| 46342007351 | 29cbaeb | All green: closures, the NixOS test with polkit on, `nixosTests.geoclue2`, and the settings of router |
| 46342669944 | 37f1d6c | `nogui` builds on aarch64-linux and aarch64-darwin, without GTK 3 |

## Closures (x86_64-linux, run 46342007351)

| | base | conditional | nogui |
| --- | --- | --- | --- |
| `geoclue2` | 126 paths, 387.0 MB, GTK 3 | 90 paths, 210.9 MB | 90 paths, 210.9 MB |
| `geoclue2-with-demo-agent` | 127 paths, 387.2 MB, GTK 3 | same as base | 98 paths, 220.9 MB |
| system `agentOn` | 641 paths, 1268.9 MB, GTK 3 | same as base | 614 paths, 1145.7 MB |
| system `agentOffWhitelisted` | 641 paths, 1269.8 MB, GTK 3 | 641 paths, 1269.8 MB, GTK 3 | 614 paths, 1146.6 MB |

`nix why-depends` shows geoclue referring to `gtk+3` directly, through the
`XDG_DATA_DIRS` of its wrappers.  `nogui` drops gtk+3, librsvg,
at-spi2-core, gsettings-desktop-schemas, pango, and harfbuzz from the
wrappers; the GIO modules of glib-networking and dconf, the typelibs, and
the gdk-pixbuf loader cache stay.  `conditional` leaves every system
unchanged, because automatic-timezoned runs its own demo agent from
`pkgs.geoclue2-with-demo-agent` whatever `enableDemoAgent` says.

## NixOS test (run 46342007351, same on all three variants)

Each machine runs automatic-timezoned with polkit on and the static source
of geoclue in Tokyo.

| Machine | geoclue2 settings | Outcome |
| --- | --- | --- |
| `agentOn` | defaults | agent registered for UID 326, time zone set to Asia/Tokyo |
| `agentOff` | `enableDemoAgent = false` | `GetClient` waits for an agent of UID 326; geoclue exits idle after 60 s and automatic-timezoned fails with `NoReply` |
| `agentOffWhitelisted` | `enableDemoAgent = false`, `whitelistedAgents = [ "geoclue-demo-agent" ]` | time zone set to Asia/Tokyo |
| `noAgents` | `enableDemoAgent = false`, `whitelistedAgents = [ ]` | waits like `agentOff` |

geoclue 2.8.2 queues every `GetClient` until an agent of the caller's UID
registers, with no timeout; the `system` flag of an application only
affects `InUse`.  The demo agent ignores a refused `AddAgent` and keeps
running.  `nixosTests.geoclue2` passed on all three variants.

## Rebuilds (runs 46340153844, compare jobs)

| | x86_64-linux | aarch64-linux | aarch64-darwin | Labels |
| --- | --- | --- | --- | --- |
| `conditional` | 636 | 595 | 4 | `10.rebuild-linux: 501-1000`, `10.rebuild-darwin: 1-10` |
| `nogui` | 638 | 597 | 4 | same |

`nogui` adds `geoclue2-with-demo-agent` and `mepo`.

## galago and router at 3141a24 (run 46342007351)

- Both use `geoclue2-with-demo-agent` as `services.geoclue2.package` and for
  the agent of automatic-timezoned; router does not use plain `geoclue2`.
- In galago, 26 derivations depend on plain `geoclue2`, three directly:
  webkitgtk 2.54.3 (ABI 4.1), xdg-desktop-portal 1.22.1, and
  gnome-settings-daemon 51.1; also nyxt 3.12.0, lutris 0.5.23, and
  xdg-desktop-portal-gtk 1.15.3.
- A router-only overlay that overrides `wrapGAppsHook3` of `geoclue2` with
  `wrapGAppsNoGuiHook` makes both geoclue of router GTK 3-free and adds 18
  derivations, of which only geoclue is a real build.  Setting
  `services.geoclue2.package` alone leaves the agent of automatic-timezoned
  on the GTK 3 build.
