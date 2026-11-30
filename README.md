<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# makima: find a supported compositor in the list of XDG_CURRENT_DESKTOP (makima#69), with #67 and #68, cargo checks, and sway under UWSM in a VM

This session checks cyber-sushi/makima#69, `udev_monitor: find a
supported compositor in a list of desktops` (yzhou216:desktop-list,
b1c2af9 on v0.10.3).  makima compared the whole XDG_CURRENT_DESKTOP with
Hyprland, sway, KDE, and niri; it now uses the first entry of the
colon-separated list that is one of them, so sway under UWSM, which sets
`sway:wlroots`, gets per-window bindings.  The guard of the first arm of
the match in set_environment is context of #68, so the change leaves it
alone: the arm of an unsupported compositor looks through the list, and
both arms call a new function with the check for kdotool.

b1c2af9 differs from ac92e53, which the runs below fetched, only in its
commit message; the trees are the same, and GitHub's
`pull/69.diff` is byte for byte the pr.diff of both runs.

`makima-desktop-list/` has, from `flake/2026-11-30-makima-session-env`:

- `apply.sh`: the change alone, and with #67 and #68 in all 13 orders of
  their subsets, with `patch -p1` (failing on fuzz) and `git apply`; every
  order of the same diffs must give the same tree, and `git merge-tree`
  merges the branch with #67 and with #68.
- `cargo.sh`: v0.10.3 with the diffs of a variant applied in order;
  cargo build, test, clippy, rustfmt on stable and nightly; `desktop.sh`
  and `smoke.sh`.  `clippy-compare.sh` compares the warnings of each
  variant with and without the change by file and message.
- `desktop.sh`: starts makima with 14 values of XDG_CURRENT_DESKTOP and
  checks the server that it reports, such as `sway:wlroots` and
  `wlroots:sway` as sway, `Hyprland:sway` as Hyprland, `KDE:sway` as KDE
  without kdotool, and `ubuntu:GNOME` and `Sway:wlroots` as unsupported.
- `smoke.sh`: the fake systemctl test of #68, with step 6b, in which the
  user manager gets `sway:wlroots`.
- `vm.nix`: the swaySession test, with UWSM 0.27 of galago starting sway
  as `uwsm start -F -- /run/current-system/sw/bin/sway`, the Exec line of
  a session entry of programs.uwsm.waylandCompositors, without `-e -D
  sway`.  It takes galago's makima from yiyuz/flake master 9e80731, which
  applies #67 and #68, without (`withoutPr`) and with (`withPr`) the
  change after them, and a `*::foot` config that turns a into b.

## Results

| Run | Outcome |
| --- | --- |
| 46391304894 | cargo with 835a163, the first version: rustfmt on stable and nightly wanted the `println!` of the new function on three lines, and step 6b read the environment before makima copied it |
| 46391932690 | cargo with ac92e53: all jobs passed.  apply: every order applies without fuzz with patch and git apply, gives one tree per set of diffs, and merges cleanly.  base, pr, 67, 67-pr, 68, 68-pr, 67-68, 67-68-pr: build, test, rustfmt stable and nightly, desktop, and smoke passed; 68 clippy warnings each, none new and none gone against the variant without the change |
| 46391932539 | VMs with ac92e53: both passed.  `withoutPr` (67.diff, 68.diff): XDG_CURRENT_DESKTOP=sway:wlroots, "unsupported compositor: sway:wlroots", foot got KEY_A for a.  `withPr` (67.diff, 68.diff, pr.diff): "Running on sway, per application bindings enabled.", foot got KEY_B for a twice and wev KEY_A; the bindings of `*` before the login and after the logout in both, one makima process from boot, no failed units |
| 46391304877, 46391437268 | VMs: evaluation error in vm.nix, then cancelled by the next push |

## Notes

- rustfmt's `fn_call_width` of 60 breaks `println!("Running on {},
  per application bindings enabled.", compositor)` over three lines; the
  parameter is named `desktop`, as the variable was, which fits.
- In this run UWSM exported the session in one step, so makima
  reinitialized once at the login, not twice as in
  `flake/2026-11-30-makima-session-env`.
