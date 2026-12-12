<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs aarch64-darwin failures with sandbox = true: pigeons, fast-hdbscan, sigwood, android sources

Nixpkgs `a39616e2c1c51a6ce9c7476f98004d7c4723dc06`, `macos-latest`, shards in
`hydramisc/`, fix in `hydramisc/fix.patch`.

- Run 48882226280, master, `sandbox = true`: pigeons fails (test
  `config_path_for_user_lands_in_that_users_home`), fast-hdbscan and sigwood
  fail (two `plscan_matrix` cannot-link tests), Android SDK with sources fails
  (unzip prompts on a case-colliding entry).
- Run 48954680583, fix, `sandbox = true`: pigeons ok, Android SDK sources ok.
  The fast-hdbscan and sigwood job was cancelled while queued.

None of the failures is caused by the sandbox; fast-hdbscan also fails on
Hydra for aarch64-linux and aarch64-darwin.
