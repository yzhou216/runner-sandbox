<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# t3code: aarch64-darwin build with Claude Code, from nixpkgs master and nixpkgs#566470

`t3code-darwin/build.sh` builds `t3code.override { enableClaude = true; }`
from a nixpkgs tree, as the flake of yzhou216 builds it for galago, checks
that the wrapper puts Claude Code on the PATH, and starts `t3 serve` to
fetch the web GUI.

Run [46786123993](https://github.com/yzhou216/runner-sandbox/actions/runs/46786123993)
on `macos-latest` (aarch64):

| nixpkgs | build | `t3 --version` | web GUI |
| --- | --- | --- | --- |
| NixOS/nixpkgs 0239e85 (master, flake lock) | success | v0.1.8 | served |
| jakob1379/nixpkgs b4f9d1f (head of #566470) | success | v0.1.8 | served |

Both trees already build t3code on aarch64-darwin, including the app
bundle in `Applications/T3 Code (Beta).app`.  The unwrapped package came
from cache.nixos.org, so Hydra builds it for aarch64-darwin; the runner
built only the wrapper and Claude Code.  The server logged
`T3 Code server is ready.` and served the page.  No agent was started, so
the Claude health check itself was not exercised.
