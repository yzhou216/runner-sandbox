<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# flake: makima that runs without a session and follows it (makima#68), with cargo checks and VM tests of router, sway, and galago's session

This session checks two changes:

- cyber-sushi/makima#68, `udev_monitor: run without a graphical session
  and follow it later` (yzhou216:follow-session, eb4813e on v0.10.3).
  makima no longer exits without a session type; it reads `systemctl
  --user show-environment` every five seconds, refreshes what it copied
  from there while variables set on the process at startup win, and
  reinitializes when XDG_SESSION_TYPE, XDG_CURRENT_DESKTOP,
  WAYLAND_DISPLAY, or DISPLAY changes.
- The flake commit `tty: replace keyd with makima on router as well`,
  9e80731 on master 3c8826d of yiyuz/flake, which applies makima#68 next
  to makima#67 and drops router's `DefaultEnvironment=XDG_SESSION_TYPE=tty`
  workaround of `flake/2026-11-30-tty-makima`.

`makima-session/` builds five variants of makima on `ubuntu-latest`:
v0.10.3, #68, #67, #67 then #68, and #68 then #67, each applied with
`patch -p1` as nixpkgs does.  Each runs cargo build, test, clippy, and
rustfmt on stable and nightly, and `smoke.sh`, which runs the binary
with a fake `systemctl` whose environment changes as a login and a
logout would, and records the environment that makima passes it.

`flake-check/` is the harness of `flake/2026-11-30-tty-makima` with base
3c8826d.  `build.nix` has `configReport`, `routerConsole` (router's
makima with no session type anywhere, PS/2 and USB keyboards, a raw
console), `swaySession` (sway under UWSM with a `*::foot` config that
turns a into b), and `galagoSession` (galago's kwm, UWSM, and makima).

## Results

| Run | Outcome |
| --- | --- |
| 46382199586 | cargo: all variants build, test (makima has no tests), and pass rustfmt on stable and nightly; clippy gives the same 68 warnings for every variant, with the same counts per lint in udev_monitor.rs; smoke passed for #68 and both combinations, and for v0.10.3 in its mode that expects an exit.  The #67 job failed only because the script ran the full smoke test on it, which still exits |
| 46383281137 | cargo again, #67 in the exit mode and without colours: all five jobs passed |
| 46383281145 | VMs with the fork commit's diff in place of the PR: `configReport` and `galagoSession` passed; `routerConsole` failed on a check that no reinitialization happened, while the two at boot come from udev; `swaySession` found `XDG_CURRENT_DESKTOP=sway:wlroots`, which the sway plugin of UWSM 0.27.2 sets and makima 0.10.3 calls unsupported.  Linux evaluation as in the series run below |
| 46384727441 | Same, sway started with `uwsm start -e -D sway`: all behaviour as expected; failed only on `foot.service`, which exits with a failure when stopped |
| 46386220199 | 9e80731 with makima#68: `configReport`, `routerConsole`, `swaySession`, and `galagoSession` passed; the macOS evaluation gives iris and lexi the same |
| 46386220168 | Series, commit 1 of 1: evaluates; treefmt check passed, `nix fmt` changes 0 files twice, `nix flake check --impure --all-systems --keep-going` passed |

Evaluation of 9e80731 against 3c8826d: galago's toplevel changes only
through `unit-makima.service` and the makima package, which gains
`68.diff`; router's loses `unit-keyd.service` and `etc-keyd-default.conf`
and gains `unit-makima.service`, the same unit as galago's, with
user.conf unchanged; their vmWithDisko, diskoImages, and
diskoImagesScript change with the toplevels; diskoScript, bcachefs-iso,
openwrt, iris, and lexi stay the same.

In run 46386220199:

- router: makima started at boot and kept PID 487 with 0 restarts, with
  no session type in the user manager, user.conf, or the unit, and no
  user session; one "unable to retrieve the session type" warning; both
  keyboards remapped, and the raw console read `61 01 1b 1b 1b 01 61 1b
  01` as expected.
- sway: before the login, `a` gave `KEY_A`; after UWSM exported the
  session, makima printed "Running on sway"; with foot focused `a` gave
  `KEY_B`, with wev focused `KEY_A` (wev got `a`), with foot focused again
  `KEY_B`; after the logout the user manager had no session type and `a`
  gave `KEY_A`.  PID 587 throughout, 0 restarts.
- galago: makima ran from boot, said "unsupported compositor: river" at
  UWSM's preload and again at its finalize, and went back to no session
  at the logout; the same bindings before, in, and after the session,
  and wev got them in the session.  PID 508 throughout, 0 restarts.

## Notes

- UWSM 0.27's sway plugin appends `:wlroots` to XDG_CURRENT_DESKTOP
  unless the desktop names are exclusive (`uwsm start -e -D sway`), and
  makima compares the whole value, so per-window bindings on sway under
  UWSM need `-e -D sway` until makima matches one entry of the list.
- UWSM exports XDG_SESSION_TYPE and XDG_CURRENT_DESKTOP before the
  compositor starts and WAYLAND_DISPLAY at finalize, about five seconds
  apart here, so makima reinitializes twice at a login.
- A transient unit of `systemd-run --user` whose program exits with a
  failure when stopped stays failed; `-p CollectMode=inactive-or-failed`
  removes it.
