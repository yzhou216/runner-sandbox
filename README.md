<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# python3Packages.deebot-client on aarch64-darwin, master vs fix

Nixpkgs a39616e2c1c51a6ce9c7476f98004d7c4723dc06, sandbox = true.

- Run 49012619973: master fails (maturin: codesign not found); fix with
  darwin.sigtool only gets past the build, then 32 test errors
  (PermissionError, local networking denied).
- Run 49017342853: master fails; fix with darwin.sigtool and
  `__darwinAllowLocalNetworking = true` passes.
