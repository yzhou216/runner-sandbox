<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# t3code: login shells of T3 Code find claude once services.t3code of nix-darwin installs the runtime packages

`t3code-darwin-path/flake.nix` builds a nix-darwin system on nixpkgs
0239e85 (the flake lock of yzhou216) with `services.t3code` and the package
of `t3code-darwin-path/t3code-package.nix`.  That file is
`pkgs/by-name/t3/t3code/package.nix` of nixpkgs with the unpushed commit
"t3code: expose the runtime packages in passthru" (0f989c3), built with
`enableClaude = true; enableOpencode = true;`.  `programs.bash` of
nix-darwin manages `/etc/bashrc`, which sources set-environment, as on
galapagos.

`t3code-darwin-path/check.sh` switches to the system, reads the PATH of the
T3 Code server with `ps -E`, and starts `/bin/bash` and the bash of the
system profile with `-l -i` in that PATH, as T3 Code starts the shell of the
user on Darwin for its terminals and for signing in to Claude with
`claude auth login`.

Run [47298352314](https://github.com/yzhou216/runner-sandbox/actions/runs/47298352314)
on `macos-latest` (aarch64) passed both jobs:

- `before`, with the module of nix-darwin/nix-darwin#1921 as pushed
  (c85e112): the server had claude-code on its PATH from the wrapper, but
  both login shells replaced the PATH through set-environment and found no
  claude, and `/run/current-system/sw/bin/claude` did not exist.  This is
  the "claude: command not found" of the sign-in on galapagos.
- `after`, with the snapshot in `nix-darwin/` (cd31248, the same commit
  with `environment.systemPackages = [ cfg.package ] ++
  cfg.package.runtimePackages or [ ]`): both login shells found
  `/run/current-system/sw/bin/claude`, which links to
  `claude-code-2.1.332` and prints `2.1.332 (Claude Code)`.
  `tests.services-t3code` of the snapshot's `release.nix`, which now checks
  that a runtime package of the stub lands in `/sw/bin`, built.

`nix-darwin/` and `t3code-darwin-path/t3code-package.nix` keep the MIT
license of their projects.
