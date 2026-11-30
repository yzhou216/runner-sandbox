<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: makima with the keyboard wildcard of makima#67 on galago, keyd kept on router, tested against keyd on two keyboards

This session checks two commits of [yiyuz/flake](https://gitlab.com/yiyuz/flake)
on top of master, a356297:

1. 520497d `flake: apply the makima pull request of nixpkgs in patched.nix`,
   which adds NixOS/nixpkgs#595374 (`nixos/makima: init`) to patched.nix,
   unchanged from `flake/2026-11-30-makima`.
2. `graphic: remap every keyboard with makima instead of keyd`, which
   enables `services.makima` on galago with the device `*` and a package
   override that applies cyber-sushi/makima#67 (a wildcard configuration
   file for every physical keyboard) at its current head, moves keyd with
   its configuration unchanged from `modules/nixos/tty` to
   `machines/router`, and drops the TODO of master.  Tested as c56c3e5,
   since reworded as fcebaf3 with the same tree dcf293c.

The harness is that of `flake/2026-11-30-makima`, with these changes:

- The base is a356297 and the series holds the 2 commits; there is no
  `base.patch`.  `flake-check-at` runs `nix flake check` at commit 2.
- run.sh trims targets without xargs, which dropped the quotes of
  `systemd.units."keyd.service"`, and `targets` compares the keyd unit of
  router (whose restart trigger names `/etc/keyd/default.conf`) and the
  makima unit and package of galago.
- build.nix: `nixpkgsPatched` also lists the configuration directory of
  makima on galago and compares the keyd unit, `/etc/keyd/default.conf`,
  and `services.keyd.keyboards` of router before and after;
  `makimaPackage` applies the patches of galago's makima to the nixpkgs
  source with GNU patch and compares its cargoDeps with the unpatched
  package; `makimaTest` is the test of the nixpkgs pull request with the
  makima of galago; `makimaWildcard` replaces `makimaKeyd`.
- `makimaWildcard` runs keyd with galago's configuration of master and
  makima with galago's configuration of the tip, each in a VM with QEMU's
  PS/2 keyboard, a USB keyboard on xhci bound with `display=seat1` to the
  console of a `bochs-display` with ID `seat1`, and a USB mouse.  QMP
  `input-send-event` without `device` reaches only the PS/2 keyboard, and
  with `device: seat1` only the USB keyboard, which the test checks with
  evtest before the daemons grab anything.  The test records the grabs of
  every input device, records every virtual keyboard of each daemon with
  evtest and merges them by time, then hot-plugs a third USB keyboard with
  QMP `device_add`, unplugs the second with `device_del`, and records
  again.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46364120225 | Series.  Commit 1 changes the toplevel of galago and router through the patched tree alone, and their vmWithDisko, diskoImages, and diskoImagesScript.  Commit 2 changes the toplevel of galago (drops `unit-keyd.service` and `etc-keyd-default.conf`, adds `unit-makima.service`) and its vmWithDisko, diskoImages, and diskoImagesScript, and changes galago's makima package; router's toplevel, vmWithDisko, diskoImages, diskoImagesScript, and keyd unit stay the same, as do every diskoScript, bcachefs-iso, openwrt, iris, and lexi.  Both commits pass the treefmt check, `nix fmt` changes nothing twice, and `nix flake check --impure --all-systems --keep-going` passed at commit 2 |
| 46364120065 | a356297 against the tip.  Evaluation on GNU/Linux and macOS: router's toplevel differs from master only through the patched tree (`etc-nix-registry.json` with `595374.diff`, `options.json`, the configuration manual page and the manual, and through the system path the restart triggers of dbus-broker and polkit), and its keyd unit is the same; iris and lexi are the same.  Build: `nixpkgsPatched`, `makimaPackage`, and `makimaTest` built; `makimaWildcard` failed in its own grab probe, which piped `timeout evtest` into `grep -q` under the driver's pipefail |
| 46365500901 | `[build]` again with the probe fixed: all four built.  `makima-config` holds only `*.toml`, a link to `-.toml`; router's keyd unit, `/etc/keyd/default.conf`, and keyd keyboards are identical before and after, and equal galago's keyboards of master.  makima#67 applies to v0.10.3 without offset or fuzz, and cargoDeps stays that of the unpatched package.  `makimaTest` passed.  `makimaWildcard` passed (below) |

In `makimaWildcard`, makima read and grabbed the PS/2 and the USB
keyboards, made one virtual keyboard for each, and left the USB mouse,
the USB tablet, the PS/2 mice, the power button, and its own virtual
devices free; keyd did the same, with one virtual keyboard.  After the
hot plug, makima reinitialized once and grabbed the new keyboard; after
the unplug, it kept the other two without reinitializing.

What the virtual keyboards emitted (`v` press, `^` release), the same on
the PS/2, the USB, and the hot-plugged keyboard:

| Keys | keyd | makima |
| --- | --- | --- |
| a, [, Caps Lock tapped, Caps Lock held with a, left Control with a | same | same |
| Caps Lock with [ | `LEFTCTRLv LEFTCTRL^ ESCv ESC^ LEFTCTRLv LEFTCTRL^` | `LEFTCTRLv LEFTCTRL^ ESCv ESC^` |
| left Control with [ | as Caps Lock with [ | as Caps Lock with [ |
| right Control with [ | as Caps Lock with [ | `RIGHTCTRLv RIGHTCTRL^ ESCv ESC^` |
| right Control with a | Control+a with `LEFTCTRL` | Control+a with `RIGHTCTRL` |
| Caps Lock with [, then a | Escape, then Control+a | Escape, then a without Control |
| Caps Lock with Shift and [ | Shift+Escape | Control+Shift+[ |
| Caps Lock on PS/2 with [ on USB, and the other way | Escape | Control+Escape: `LEFTCTRLv ESCv ESC^ LEFTCTRL^` |
| Caps Lock on PS/2 with a on USB | Control+a | Control+a |

## Notes

- The NixOS test driver runs commands under `set -euo pipefail`, so a
  probe such as `timeout 2 evtest DEV | grep -q TEXT` fails whenever
  `timeout` kills evtest, whatever grep finds.  Write
  `(timeout 2 evtest DEV || true) | grep -q TEXT`.
- QEMU sends keys from QMP `input-send-event` to the keyboard activated
  last among those not bound to a console.  A USB keyboard with
  `display=<id>` of a
  display device takes only the keys sent with `device: <id>`, which lets
  one VM test two keyboards; QEMU ignores a wrong `display` silently, so
  check the routing in the guest.
- makima#67 never matches devices made through uinput, so a second
  keyboard for such a test has to be an emulated one, not a uinput one.
- QEMU's PS/2 keyboard sends no typematic repeats, so makima, which
  forwards the repeats of the physical keyboard, emitted none while Caps
  Lock was held on it; on the USB keyboard, whose repeats the kernel
  makes, both emitted 24 in a second.
