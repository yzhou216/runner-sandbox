<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: makima in place of keyd through patched.nix, with a NixOS test against keyd

This session checks two commits of [yzhou216/flake](https://github.com/yzhou216/flake)
on top of `refactor/integration-9` (3141a24 with group 7 and group 8):

1. `flake: apply the makima pull request of nixpkgs in patched.nix`, which
   adds NixOS/nixpkgs#595374 (`nixos/makima: init`) to the nixpkgs pull
   requests of patched.nix, applied at its current head without a pinned
   commit or hash.  Tested as ec377db, since reworded as b872897 with the
   same tree 9f7fed9.
2. `graphic: remap the internal keyboard with makima instead of keyd`, which
   removes keyd from `modules/nixos/tty/peripherals.nix` and enables
   `services.makima` for user `yiyu` in `modules/nixos/graphic/peripherals.nix`,
   with this configuration for "AT Translated Set 2 keyboard":

   ```toml
   [remap]
   KEY_CAPSLOCK = ["KEY_LEFTCTRL"]
   KEY_LEFTCTRL-KEY_LEFTBRACE = ["KEY_ESC"]
   KEY_RIGHTCTRL-KEY_LEFTBRACE = ["KEY_ESC"]
   ```

   Tested as 0ed5742, since reworded as 41e414d with the same tree 16b269d.

The harness is that of `flake/2026-11-30-integration-9` (`flake-check/`,
`.github/workflows/flake-check.yml` and `flake-series.yml`), with these
changes:

- There is no `base.patch`; the series holds all 7 commits on 3141a24, and
  `flake-check/flake-check-at` runs `nix flake check` at commits 6 and 7.
- The build job of `flake-check.yml` can use KVM, as in
  `nixpkgs/2026-11-30-geoclue2-nogui`.
- `flake-check/build.nix` has `nixpkgsPatched`, which builds the patched
  nixpkgs tree of the candidate and reports what differs from the nixpkgs
  input and the makima configuration of galago; `makimaTest`, the NixOS test
  of the pull request; and `makimaKeyd`, a NixOS test with two machines, one
  running keyd with galago's configuration before the change and one running
  makima with galago's configuration after it.  Key presses and releases go
  through QMP `input-send-event` to the PS/2 keyboard of QEMU, which the
  kernel names "AT Translated Set 2 keyboard" as on galago, and evtest
  records what each daemon's virtual keyboard emits.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46356174033 | Series of the 7 commits, each against the ones before it.  Commits 1 and 2 change only router's toplevel and what is built from it, commits 3 and 5 the disko scripts of galago and router, and commit 4 only the treefmt check.  Commit 6 changes the toplevel of galago and router through the patched tree alone (`etc-nix-registry.json`, `options.json`, the manual and the configuration manual page, and so the system path), and their vmWithDisko, diskoImages, and diskoImagesScript; their diskoScript, bcachefs-iso, openwrt, iris, and lexi stay the same.  Commit 7 changes the toplevel of galago by dropping `unit-keyd.service` and `etc-keyd-default.conf` and adding `unit-makima.service`, and the toplevel of router by dropping keyd and the uinput module, udev rule, and group that keyd enabled.  Every commit passes the treefmt check, `nix fmt` changes nothing twice, and `nix flake check --impure --all-systems --keep-going` passed at commits 6 and 7 |
| 46356174041 | `[build]` of 3141a24 against the tip: `nixpkgsPatched` built, with #550395, #566470, and #595374 applied and no rejects; `makimaTest` passed; `makimaKeyd` passed, with keyd and makima the same in every case that galago's configuration describes, and different in three others (below).  Its evaluation of the tip against 3141a24 matches the series combined |

What the virtual keyboard of each daemon emitted (`v` press, `^` release):

| Keys | keyd | makima |
| --- | --- | --- |
| Caps Lock tapped | `LEFTCTRLv LEFTCTRL^` | same |
| Caps Lock held with a | `LEFTCTRLv Av A^ LEFTCTRL^` | same |
| Caps Lock with [ | `LEFTCTRLv LEFTCTRL^ ESCv ESC^ LEFTCTRLv LEFTCTRL^` | `LEFTCTRLv LEFTCTRL^ ESCv ESC^` |
| left Control with [ | as Caps Lock with [ | as Caps Lock with [ |
| right Control with [ | as Caps Lock with [ | `RIGHTCTRLv RIGHTCTRL^ ESCv ESC^` |
| Caps Lock with [, then a | Escape, then Control+a | Escape, then a without Control |
| Caps Lock with Shift and [ | Shift+Escape | Control+Shift+[ |

## Notes

- QEMU's PS/2 keyboard sends no typematic repeats, so makima, which forwards
  the repeats of the physical keyboard, emitted none while Caps Lock was
  held, and keyd, whose virtual keyboard repeats on its own, emitted 24 in a
  second.  This says nothing about real hardware.
- makima exits at startup until the user manager has `XDG_SESSION_TYPE` or
  `WAYLAND_DISPLAY`; the test checks that it does, then sets what UWSM
  exports on galago.
