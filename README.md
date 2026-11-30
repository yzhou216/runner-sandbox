<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# scrollreversed: nix-darwin module, switched, reconfigured, and removed on macOS

Tested an unpushed series that adds a nix-darwin module, `darwinModules.default`,
to [scrollreversed](https://github.com/yzhou216/scrollreversed), on top of its
`discrete-scroll` branch.  `scrollreversed/` holds the tree of its last commit,
and `scrollreversed.bundle` the branches `master` and `darwin-module`.

## How

[.github/workflows/scrollreversed-darwin-module.yml](.github/workflows/scrollreversed-darwin-module.yml)
runs three jobs:

- `check` (ubuntu-latest and macos-latest): `nix flake check` of the snapshot,
  which on Darwin builds the package and runs the module's own check, then
  `nix fmt` with an empty diff required.  On GNU/Linux it also evaluates the
  module's check with the nixpkgs input overridden to nixpkgs-unstable and
  master; on Darwin it renders the manual pages.
- `switch` (macos-latest, macOS 26.7.2 arm64): copies
  [darwin/flake.nix](darwin/flake.nix) out of the repository, points its
  `scrollreversed` input at the snapshot with `nixpkgs.follows` set to
  nixpkgs-unstable (another revision than the one scrollreversed locks), and
  drives it with [darwin/test.sh](darwin/test.sh) as the primary user
  `runner`.  The configurations keep the runner's Nix and shell files
  (`nix.enable`, `programs.bash.enable`, and `programs.zsh.enable` false).

The switch job, in order:

1. Configurations that must fail to evaluate: natural scrolling turned on,
   a misspelled key (`settings.devices`), and `lines = 256`.
2. The `lines` configuration evaluated with nixpkgs master.
3. Switch to `lines` (`settings.lines = 3`, natural scrolling false as in the
   user's flake): the property list in `~/Library/LaunchAgents`, its keys and
   arguments, the generated TOML, `launchctl print gui/501/...` running,
   `defaults read -g com.apple.swipescrolldirection` = 0, and the manual
   pages in `/run/current-system/sw`.
4. Accessibility granted through `TCC.db` for the store path of the binary,
   as `probe/` of `scrollreversed/2026-11-29-discrete-scroll` did; then
   [probe/observe.swift](probe/observe.swift) posts wheel and trackpad events
   and compares them with [probe/expected/lines.txt](probe/expected/lines.txt).
5. Switch to `trackpad` (`device = "trackpad"`, `lines = 3`, natural
   scrolling left to the module): new PID, new configuration file, the tap
   logged with the new settings, and events as in
   [probe/expected/trackpad.txt](probe/expected/trackpad.txt).
6. Switch to `disabled`, which keeps another user agent: no property list,
   no loaded agent, no process, no package, and events unreversed
   ([probe/expected/none.txt](probe/expected/none.txt)).
7. Switch to `trackpad` again, then to `bare`, which has no user agent at
   all: the agent is left running.
8. Switch to `trackpad`, then to `bare` with
   [darwin/nix-darwin-user-agents.patch](darwin/nix-darwin-user-agents.patch)
   applied to the locked nix-darwin: the agent is removed.

## Runs

| Run | What | Outcome |
| --- | --- | --- |
| 46326081304 | First version, nix/dev/flake.lock made by the job | `check` passed on both; `switch` passed up to the switch to a configuration without user agents, where the agent stayed |
| 46327163957 | Lock committed, assertion message reworded, steps 6 to 8 | All three jobs passed |
| 46328293262 | Final series: the wording of the Accessibility paragraph in the module and README | All three jobs passed, with the same results |

## Findings

- nix-darwin (594c680c) runs `system.activationScripts.userLaunchd`, which
  also removes user agents that left the configuration, only while
  `launchd.user.agents` or `launchd.user.envVariables` is non-empty.
  Disabling the last user agent thus leaves its property list in
  `~/Library/LaunchAgents` and the agent running (step 7).  Running the
  script whenever `system.primaryUser` is set fixes it (step 8).
- With another user agent present, nix-darwin's
  `sudo --user=runner -- launchctl unload`, which has no `launchctl asuser`,
  did unload the agent from `gui/501`, since the job's shell runs in the
  runner's Aqua session (`launchctl managername` is `Aqua`).
- After the grant through `TCC.db` and a restart of tccd, the waiting
  daemon installed its tap in the same process ("Accessibility access
  granted"), without the restart that its code falls back to.  The grant
  stayed valid across the switches that kept the store path of the binary.
- nix-darwin leaves `com.apple.swipescrolldirection` at 0 when the module is
  disabled; it does not restore defaults that a configuration stops setting.
