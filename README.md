<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# t3code: services.t3code of nix-darwin#1921, its release test and switches on macOS

`t3code-darwin-module/flake.nix` builds throwaway nix-darwin systems from
the branch of [nix-darwin/nix-darwin#1921](https://github.com/nix-darwin/nix-darwin/pull/1921)
(`yzhou216/nix-darwin` at c85e112) on nixpkgs-unstable 1916008, and
`t3code-darwin-module/test.sh` checks them after a switch.

Run [46792610653](https://github.com/yzhou216/runner-sandbox/actions/runs/46792610653)
on `macos-latest` (aarch64) passed every step:

- `tests.services-t3code` of the pull request's `release.nix` built.
- With `services.t3code.enable` and the package built with
  `enableClaude = true`, the user agent `org.nixos.t3code` of `runner`
  served the web GUI on 127.0.0.1:3773.  Its server ran from `$HOME`, with
  claude-code, codex, gh and git ahead of `/usr/bin:/bin:/usr/sbin:/sbin`
  on its PATH, and `/run/current-system/sw/bin/t3` linked to the package.
- After `kill`, launchd started the server again (KeepAlive) and it served
  the page.
- After a switch to a system without the module, but with another user
  agent, the property list was gone, the agent was unloaded, and nothing
  served the port.

The first run, [46789952849](https://github.com/yzhou216/runner-sandbox/actions/runs/46789952849),
failed only on the test's `command -v t3`, since the job's shell does not
have the system profile on its PATH.

After the agent got the system path of nix-darwin (6e25e2c of the pull
request), run [46825608107](https://github.com/yzhou216/runner-sandbox/actions/runs/46825608107)
passed again.  The server's PATH held claude-code, codex, gh and git, then
`/Users/runner/.nix-profile/bin` with `$HOME` expanded by the start script,
`/run/current-system/sw/bin`, `/nix/var/nix/profiles/default/bin` and the
defaults of macOS.  In that run the check for an unexpanded `$HOME` used
`! grep`, which `set -e` ignores; the outcome above comes from its
artifacts, and the check now fails its step on its own.

Run [46835487951](https://github.com/yzhou216/runner-sandbox/actions/runs/46835487951)
compared the PATH of the server's resource monitor, which T3 Code starts
after reading the PATH of the login shell, for c85e112 and 6e25e2c of the
pull request.  Both got the runner's login PATH, so that reading works
under launchd.  `/run/current-system/sw/bin` was missing for c85e112 only
because the throwaway configuration leaves the runner's zsh files alone.
On galapagos, which runs c85e112 with its own shell setup, the resource
monitor had `/run/current-system/sw/bin` and the profiles of Nix, so the
export of 6e25e2c was unnecessary and the pull request went back to
c85e112.
