# nixpkgs: __darwinAllowLocalNetworking fixes built on aarch64-darwin with sandbox = true

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Packages that failed in nixpkgs-review batch runs on aarch64-darwin with
`sandbox = true` because their tests bind or connect to loopback without
`__darwinAllowLocalNetworking = true`.  `relaxed` sandboxes such derivations
the same way, so the failures hit `relaxed` too; Hydra builds Darwin with the
sandbox off and does not see them.

`localnet/build.sh` builds each attribute from Nixpkgs master 214cb3b6bf9d
(`master`) or with `localnet/fix.patch` applied (`fixed`), with a dummy
attribute so nothing is substituted from Hydra's unsandboxed builds.
`.github/workflows/nixpkgs-darwin-local-networking.yml` runs it on
`macos-latest` (aarch64).

## Runs

- 48764642626, `sandbox = true`, 38 attributes, master and fixed:
  - master fails, fixed passes: tusd, fastcrw, brutespray, matterircd,
    phrase-cli, gpodder, icloudpd, josh, kube-state-metrics, mealie, nfpm,
    ocm-cli, parlay, pat, goeland, pyroscope, rbw, spruce, src-cli, trillian,
    seaweedfs-vector, seaweedfs-volume, seaweedfs-worker, and
    python3Packages aioautomower, checkdmarc, jsonrpc-async, renault-api,
    uploadserver, workos.
  - master passes (no fix needed): marmite, sesh, python3Packages.pyatmo.
  - not evaluable: python314Packages.humanbound (`broken` on master).
  - fixed still fails: cartography (blocked by the flaky `test_admit` of
    google-cloud-aiplatform), cook-cli, koffan, meshstack-cli,
    python3Packages.ha-mcp.
- 48807111857, reruns with the fix:
  - koffan passes twice with `sandbox = true` (the first failure was flaky).
  - meshstack-cli fails twice with `sandbox = true` (`TestRetry`, connection
    refused and reset on 127.0.0.1) and passes with `sandbox = false`.
  - python3Packages.ha-mcp fails three busy-port tests with and without the
    sandbox; Hydra fails ha-mcp 9.1.0 on aarch64-darwin on the same three.
  - cook-cli timed out at 30 minutes without the sandbox, still compiling.
  - cartography and python313Packages.pymatgen: overrides did not evaluate
    or broke a dependency; redone in the next run.
- 48818446425, with the ha-mcp busy-port tests disabled on darwin:
  - cartography: master fails 45 tests with `PermissionError`, fixed passes.
  - cook-cli passes with `sandbox = false` and fails two file-change tests
    with `sandbox = true` and the flag, so the flag alone does not fix it.
  - python3Packages.ha-mcp: the busy-port tests are gone; one
    order-dependent test (`test_environment_guidance_comes_first[error2]`)
    failed once.

## Outcome

Fork branch `darwin-local-networking` (not pushed) holds 33 commits on
214cb3b6bf9d: the flag for the 31 attributes verified above (koffan and
cartography included) and for python3Packages.ha-mcp, and the ha-mcp darwin
test change.  meshstack-cli and
cook-cli need more than the flag and are left out.
