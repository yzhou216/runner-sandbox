<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Darwin sandbox = true builds of cspell, etherpad-lite and drawio

Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06 on aarch64-darwin.

- Run 48878714034 (master, sandbox = true): cspell fail, etherpad-lite fail,
  drawio ok.
- Run 48954695789: debug build of cspell.  The pnpm 12 shim of a workspace
  package runs under /bin/sh (bash 3.2) and calls `command -p sed`, which
  reaches /usr/bin/sed, hidden by the sandbox ("sed: command not found").
- Run 48969864923 (node/fix.patch, sandbox = true): cspell ok, etherpad-lite
  ok.  The fix runs `patchShebangs` on workspace `node_modules/.bin`
  directories on Darwin.
