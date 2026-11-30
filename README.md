<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: makima in place of keyd on headless router, with VM tests of router's console and of galago's session with a tty default

This session checks one commit of [yiyuz/flake](https://gitlab.com/yiyuz/flake)
on top of master, fcebaf3:

- `tty: replace keyd with makima on router as well`, which moves
  services.makima, with its package override for cyber-sushi/makima#67,
  from `modules/nixos/graphic` to `modules/nixos/tty`, drops keyd from
  `machines/router`, and gives router's user manager
  `DefaultEnvironment=XDG_SESSION_TYPE=tty` through
  `systemd.user.settings.Manager`.  Tested with tree 2528df0 (as 51cb04b,
  since reworded as f8fc267 with the same tree).

The harness is that of `flake/2026-11-30-makima-wildcard`, with these
changes: the base is fcebaf3, the series holds the one commit, there is
no `base.patch`, `flake-check-at` runs `nix flake check` at commit 1, and
`targets` compares the makima unit and package of galago and router and
router's keyd unit.  `build.nix` has three attributes:

- `configReport`: keyd and makima on both machines before and after,
  makima of router against galago's, and every `/etc/systemd/user.conf`.
- `routerConsole`: a `router` node with router's makima and user.conf,
  yiyu lingering, nobody logged in and nothing exported, against a
  `galago` node with galago's makima and the variables that UWSM exports,
  each with QEMU's PS/2 keyboard and a USB keyboard bound to a second
  display (`device: seat1`).  It records both virtual keyboards with
  evtest for the cases of `flake/2026-11-30-makima-wildcard`, and the
  bytes that a raw virtual console on router reads.
- `galagoSession`: three nodes with galago's kwm, UWSM, and makima, which
  log in on tty1 to a profile that runs `uwsm check may-start` and the
  UWSM entry of kwm (river with `uwsm finalize` and kwm): `plain` with
  galago's user.conf, `ttydefault` with router's, and `svcenv` with
  galago's user.conf and `XDG_SESSION_TYPE=tty` on makima.service alone.
  Before the login it starts gpg-agent and PipeWire, as galago's user
  manager does, and lists every user service with its
  `XDG_SESSION_TYPE`; in the session it records the virtual keyboard
  with evtest and what wev, a Wayland client, gets; then `uwsm stop`.

All runs used `ubuntu-latest`, and `macos-latest` for the Darwin
configurations.

## Results

| Run | Outcome |
| --- | --- |
| 46371194343 | First try, with `systemd.user.extraConfig`, which the nixpkgs of flake.lock (7387b85) has removed in favour of `systemd.user.settings.Manager`; router's user.conf stayed empty and the VM tests failed to evaluate.  The GNU/Linux evaluation stopped on targets named `environment.etc."systemd/user.conf"`, whose `/` run.sh takes as a directory.  macOS: iris and lexi the same |
| 46371216198 | Series of that first try; failed, superseded |
| 46374284222 | `settings.Manager`.  Evaluation: galago's toplevel, diskoScript, vmWithDisko, diskoImages, diskoImagesScript, makima unit and package the same; router's toplevel changes (loses `unit-keyd.service` and `etc-keyd-default.conf`, gains `unit-makima.service`, changes `etc-systemd-user.conf`; the system path stays), with its vmWithDisko, diskoImages, and diskoImagesScript; its diskoScript stays; router's makima unit is galago's (`qk68zy88vwvs`); bcachefs-iso, openwrt, iris, and lexi the same; treefmt check passed, `nix fmt` changes nothing twice.  Build: `configReport` and `routerConsole` passed; `galagoSession` failed in its own check, which counted one virtual keyboard where NixOS's virtio keyboard made two |
| 46374302578 | Series: commit 1 evaluates, with the same table as above; the treefmt check passed, `nix fmt` changed 0 files twice, and `nix flake check --impure --all-systems --keep-going` passed.  The summary job shows "no results" for it, a glitch of summarize-series.sh; the job's own results are in `results-linux-1` |
| 46375476756 | `galagoSession` without the virtio keyboard, two nodes: everything recorded; failed only on a comparison of user units whose instance names hold PIDs (`wayland-session-bindpid@<pid>`) |
| 46376869511 | `galagoSession` with three nodes, PIDs dropped from instance names: passed, below |

### router (`routerConsole`, run 46374284222)

makima started at boot with nobody logged in (only the `manager` session
of the user manager) and nothing exported; the user manager had
`XDG_SESSION_TYPE=tty` and no `WAYLAND_DISPLAY`.  makima started at 9.4 s,
before `user@1000.service` was up at 11.3 s, exited once, and started for
good at 13.2 s, grabbing the PS/2 and USB keyboards and nothing else.
Every case on both keyboards and across them gave the same events as on
the galago node, the same as the makima column of
`flake/2026-11-30-makima-wildcard`; for example Caps Lock with [ gives
`LEFTCTRLv LEFTCTRL^ ESCv ESC^` and left or right Control with [ gives
Escape.  A raw virtual console on router read `61 01 1b 1b 1b 01 61 1b
01` for a, Caps Lock with a, Caps Lock with [, left and right Control
with [, Caps Lock held 1 s then a, a on USB, Caps Lock with [ on USB,
and Caps Lock on PS/2 with a on USB.

### galago's session (`galagoSession`, run 46376869511)

| | plain | ttydefault | svcenv |
| --- | --- | --- | --- |
| user manager before the login | no session type | `XDG_SESSION_TYPE=tty` | no session type |
| makima 30 s before the login | restarting, 12 restarts | running since boot, 1 restart at boot | running since boot, 0 restarts |
| user services before the login (dbus-broker, gpg-agent, PipeWire, WirePlumber, a probe) | no session type | all `XDG_SESSION_TYPE=tty` | no session type |
| failed user units before, in, and after the session | none | none | none |
| user manager in the session | `wayland`, `wayland-1`, `river` | same | same |
| user units active in the session | as listed in the report | same as plain | same as plain |
| services started before the login, in the session | no session type | still `XDG_SESSION_TYPE=tty` | no session type |
| makima in the session | started at the login, 16 restarts before it | process of boot | process of boot |
| keys in the session (evtest and wev) | as configured | same as plain | same as plain |
| user manager after `uwsm stop` | no session type | `XDG_SESSION_TYPE=tty` | no session type |
| makima after the logout | still running | still running | still running |

wev got `Control+a` for Caps Lock with a, `Escape` for Caps Lock with [
and for left and right Control with [, and `Shift+Control+braceleft` for
Caps Lock with Shift and [, on all three nodes.

## Notes

- nixpkgs at 7387b85 has removed `systemd.user.extraConfig`; set
  `systemd.user.settings.Manager.<Key>` instead, which renders
  `Key=value` lines under `[Manager]`.
- run.sh names result files after targets, so a target with `/` in an
  attribute name, such as `environment.etc."systemd/user.conf"`, breaks
  it; compare such files in `build.nix`.
- NixOS test VMs have a virtio keyboard unless
  `virtualisation.qemu.virtioKeyboard = false`, which a test that counts
  keyboards needs.
- `setpriv --reuid=yiyu --regid=users --init-groups env
  XDG_RUNTIME_DIR=/run/user/1000 ...` runs `systemctl --user` as a user
  without PAM, so without a logind session, unlike `machine.systemctl(...,
  user)`, which uses `su -l`.
- river with kwm runs under UWSM in a NixOS test VM with
  `-vga none -device virtio-gpu-pci` and `WLR_RENDERER=pixman`, and wev,
  started with `systemd-run --user` through `stdbuf -oL`, gets the
  keyboard focus from kwm.
