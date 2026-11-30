<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# nixos/automatic-timezoned of nixpkgs: demo agent whitelist and polkit fixes, NixOS tests under KVM

Tests two fixes of `nixos/modules/services/system/automatic-timezoned.nix`,
each one commit of yzhou216/nixpkgs on top of e713fda (nixos-unstable on
2026-11-29, part of master; the module is the same on master e540d35):

- `demo-agent` (f87a7d7, branch `automatic-timezoned-demo-agent`):
  `services.geoclue2.whitelistedAgents = lib.mkOptionDefault [ "geoclue-demo-agent" ];`
- `polkit` (180b659, branch `automatic-timezoned-polkit`):
  `security.polkit.enable = true;`

`.github/workflows/nixpkgs-automatic-timezoned-fixes.yml` runs:

- `test` (`automatic-timezoned/run.sh`), for `base`, `demo-agent`, `polkit`,
  and `both`, on `ubuntu-latest` with KVM: the configurations of
  `automatic-timezoned/eval.nix`, the NixOS test of
  `automatic-timezoned/tests.nix`, the driver of `nixosTests.geoclue2` run
  outside the sandbox, and `nix-build ci -A fmt.check`.  The tree goes in
  without `.git`, so derivations differ only by the change.
- `rebuilds` and `compare` (`automatic-timezoned/rebuilds.sh`):
  `eval.singleSystem`, `eval.diff`, `eval.combine`, and `eval.compare` of
  `ci/` for x86_64-linux, as the eval workflow of nixpkgs runs them.

## Runs

| Run | Commit | Outcome |
| --- | --- | --- |
| 46354130382 | c062dfb | All green: every machine as expected in all four variants, `nixosTests.geoclue2`, formatting, and rebuild counts |
| 46355309595 | 17e51e7 | All green, same test results; systems without the manual, and the error of a plain `security.polkit.enable = false` |

## NixOS test (both runs)

Every machine runs automatic-timezoned with the static source of geoclue
in Tokyo.  The test asserts each outcome and its reason.

| Machine | Settings | base | demo-agent | polkit | both |
| --- | --- | --- | --- | --- | --- |
| `defaults` | nothing else | polkit | polkit | Tokyo | Tokyo |
| `polkitOn` | `security.polkit.enable = true` | Tokyo | Tokyo | Tokyo | Tokyo |
| `agentOff` | polkit on, `enableDemoAgent = false` | agent | Tokyo | agent | Tokyo |
| `gnome` | `services.desktopManager.gnome.enable = true` | agent | Tokyo | agent | Tokyo |

- polkit: `Failed to set the timezone: org.freedesktop.DBus.Error.AccessDenied: Permission denied`
  about 20 s after boot; the agent registered and polkit is absent.
- agent: geoclue logs `Client ... waiting for agent for user ID '326'`,
  then `Service not used for 60 seconds. Shutting down..`, and
  automatic-timezoned fails with
  `Failed to get a GeoClue client: org.freedesktop.DBus.Error.NoReply: Remote peer disconnected`;
  the whitelist is `gnome-shell;io.elementary.desktop.agent-geoclue2`.
- Tokyo: `New agent for user ID '326'` and
  `Set timezone to "Asia/Tokyo"`.

`nixosTests.geoclue2` passed in all four variants; its derivation is the
same in all of them.

## Evaluation (run 46355309595)

| Configuration | whitelist base | whitelist demo-agent | polkit base | polkit polkit |
| --- | --- | --- | --- | --- |
| automatic-timezoned | gnome-shell, elementary, demo agent | same | off | on |
| with `enableDemoAgent = false` | gnome-shell, elementary | gnome-shell, elementary, demo agent | off | on |
| with GNOME | gnome-shell, elementary | gnome-shell, elementary, demo agent | on | on |
| with Pantheon | gnome-shell, elementary | gnome-shell, elementary, demo agent | on | on |
| with its own `whitelistedAgents = [ "example-agent" ]` | example-agent | example-agent | off | on |
| GNOME or geoclue2 alone | unchanged | unchanged | | |

- With `documentation.nixos.enable = false`, systems without
  automatic-timezoned keep the same derivation in every variant, and so
  does automatic-timezoned with the demo agent on under `demo-agent`.
  With the manual on, every system changes, since its options
  documentation builds from the sources of `nixos/`.
- Under `polkit`, a plain `security.polkit.enable = false` fails with
  ``The option `security.polkit.enable' has conflicting definition values``;
  `lib.mkForce false` evaluates.

## Rebuilds (run 46354130382, x86_64-linux)

Each fix changes three attributes, `nixos-install-tools`,
`release-checks`, and `tests.nixos-functions.nixos-test`, which gives
`10.rebuild-linux: 1-10`; darwin was not evaluated.
