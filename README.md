<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs zig.fetchDeps under the aarch64-darwin sandbox (CertificateBundleLoadFailure)

Nixpkgs `a39616e2c1c51a6ce9c7476f98004d7c4723dc06`, `macos-latest` (arm64)
runners.  `zig/build.sh` substitutes each `<attr>.zigDeps` fixed-output
derivation and rebuilds it with `nix-store -r --check`, so the fetch runs on
the runner and its output is compared with Hydra's.

## Cause

On macOS, `std.crypto.Certificate.Bundle.rescanMac` reads
`/System/Library/Keychains/SystemRootCertificates.keychain` and
`/Library/Keychains/System.keychain` and fails on the first one it cannot
read.  The Seatbelt sandbox denies both, so every `zig build --fetch` fails
with `CertificateBundleLoadFailure`.  `/Library/Keychains` is outside the
allowed impure host prefixes, so `__impureHostDeps` alone cannot fix it.

## Fix (`zig/fix.patch`)

- Zig on Darwin only: patch `rescanMac` to skip keychains that cannot be
  read (one patch for 0.14 and 0.15, one for 0.16 and 0.17).
- `zig.fetchDeps`: `__impureHostDeps` for
  `/System/Library/Keychains/SystemRootCertificates.keychain` (emitted on
  Darwin only).

Linux derivations are unchanged.  The fixed variant builds Zig on the runner;
Zig 0.15 and later need `--maxrss` (overlay in `build.sh`, test only), since
their stage 3 build declares more memory than the runner's 7 GB.

## Runs

| Run | Variant | Sandbox | Result |
| --- | --- | --- | --- |
| 48881801947 | master | true | all 7 deps (ziggity, ncdu, zf, zls 0.14 to 0.17) fail with CertificateBundleLoadFailure; ziggity itself builds |
| 48881801947 | master | false | ziggity, zls_0_14, zls_0_16 deps pass |
| 48890064470 | fixed | true | zls_0_14 deps pass; Zig 0.15+ builds refused (memory limit) |
| 48954798608 | fixed | true | ziggity, ncdu, zf, zls_0_15 deps pass; ziggity builds |
| 48954798608 | fixed | false | ziggity deps pass |
