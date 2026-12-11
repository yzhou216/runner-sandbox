# nixpkgs: atomgit-cli, aiounifi and pymodbus on aarch64-darwin under sandbox = true

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

These three attributes failed in `nixpkgs-review` batch runs on
aarch64-darwin with `sandbox = true`, which looked like the missing
`__darwinAllowLocalNetworking = true;` that the earlier session
`nixpkgs/2026-12-11-darwin-local-networking` added to about 30 packages.

They already have it on master.  `localnet2/shard-localnet.txt` therefore
builds them from master a39616e2c1c5 with no patch, and
`localnet2/shard-collide.txt` builds the python313 and python314 variants of
aiounifi and pymodbus in one `nix-build` call, as `nixpkgs-review` does, with
`CONCURRENT=1`.

## State of the flag on master a39616e2c1c5

- `atomgit-cli`: `__darwinAllowLocalNetworking = finalAttrs.finalPackage.doCheck;`
  from 196bb8282e36 (2026-12-08).  The reviewed PR built from adfd626499cc
  (2026-12-06), which lacks the commit, so its failure
  (`httptest: failed to listen on a port: listen tcp6 [::1]:0: bind: operation
  not permitted`) was fixed before this session.
- `python3Packages.aiounifi`: `__darwinAllowLocalNetworking = true;` from
  bcac77d986f8.
- `python3Packages.pymodbus`: `__darwinAllowLocalNetworking = true;` from
  afcb5f21bb7f.

## Runs

- 48880135113, `macos-latest` (aarch64), master a39616e2c1c5:
  - `master` x `sandbox = "true"`, shard `localnet`: all pass.
    atomgit-cli 111 s, aiounifi 18 s, pymodbus 94 s.
  - `master` x `sandbox = "false"`, shard `localnet`: all pass.
    atomgit-cli 125 s, aiounifi 21 s, pymodbus 95 s.
  - `master` x `sandbox = "true"`, shard `collide`: python3.14-aiounifi fails
    `OSError: [Errno 48] Address already in use` on `('127.0.0.1', 8443)`,
    while python3.13-aiounifi, built in the same `nix-build` call, holds that
    port.  That is the same error review run 597886 reported, so the review
    failure is a fixed test port shared by two builds, not a missing flag.
    python3.13-aiounifi, python3.13-pymodbus and python3.14-pymodbus passed in
    that shard; review run 597911 reported the same `[Errno 48]` on
    `('127.0.0.1', 9118)` for python3.14-pymodbus next to a running
    python3.13-pymodbus, but the two suites did not overlap in this run.

## Outcome

No Nixpkgs change: the flag is on master for all three, and all three pass
with `sandbox = true` when built on their own.  The aiounifi and pymodbus
review failures happen because one build of each interpreter version binds a
fixed port (`8443`, `9118`) and the two versions are built at the same time;
the fix would be to give those tests an ephemeral port, which is not a
Darwin-only change and not part of this session.
