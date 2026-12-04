<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# t3code: PATH of the nixpkgs app bundle installed as nix-darwin installs it

`t3code-darwin-app/check.sh` builds
`t3code.override { enableClaude = true; enableOpencode = true; }` from
nixpkgs 0239e85 (the flake lock of yzhou216), puts its `/Applications` in a
`buildEnv` and copies it with the rsync flags of nix-darwin's
`modules/system/applications.nix`, opens `T3 Code (Beta).app`, and reads
the PATH of the running processes with `ps -wwE`.  The bundle of
`t3code.unwrapped` runs afterwards as a control.

Run [47243523896](https://github.com/yzhou216/runner-sandbox/actions/runs/47243523896)
on `macos-latest` (aarch64):

- The copied bundle executable of the wrapped package is the binary wrapper
  of `bin/t3code-desktop` (50528 bytes, naming
  `claude-code-2.1.332`), not the unwrapped one (50160 bytes).  The relative
  link `../../../../bin/t3code-desktop` of the unwrapped bundle survives
  `symlinkJoin`, and `rsync --copy-unsafe-links` copies the wrapper it
  resolves to.
- The Electron main process, its helpers, and the server child all start
  with Claude Code, Codex, and opencode at the head of their PATH.
- The control's main process lacks them, but its server child started with
  them anyway: the desktop app caches the PATH in
  `~/Library/Application Support/t3code-v2/shell-environment-cache.json`,
  keyed only by platform, home, `SHELL`, and `ZDOTDIR`, and starts from the
  cache before a background refresh replaces it.  The check fails on that
  control for this reason; the control needs a fresh state directory.

So the app bundle of nixpkgs runs through the wrapper on nix-darwin, and
the job's failure comes from the control, not from the package.
