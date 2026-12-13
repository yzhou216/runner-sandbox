<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs on aarch64-darwin: pyshark, wireshark and dependents under sandbox = true

Nixpkgs `a39616e2c1c51a6ce9c7476f98004d7c4723dc06`, runner `macos-latest`
(macOS 26.7, Apple M1).  Files are in `sbwire/`.

Results:

- `wireshark` (wireshark-qt 4.6.10) builds with `sandbox = true`, run
  48879297984.  The 5.0.0 failure of PR 596904 is a CMake check, "Qt version
  6.12.0 requires CMAKE_OSX_DEPLOYMENT_TARGET (14.0) >= 14.4", not the sandbox.
- `python3Packages.pyshark` fails with `sandbox = true` and passes with
  `sandbox = false` (run 48879297984): four `test_get_dumpcap_interface_parameter`
  cases run `tshark -D`, which exits 13 because `dumpcap -D` segfaults.
- `dissect-cobaltstrike` and `python-roborock` only fail because pyshark does.
- Cause: backtrace (run 49072458599) is `if_info_new` ->
  `SCNetworkInterfaceGetLocalizedDisplayName` -> `localizeNumberString` ->
  `CFNumberFormatterCreateNumberFromString` with a NULL formatter.  `fs_usage`
  (run 49074882017) shows it reads `/usr/share/icu/icudt78l*`, and denying
  `/usr/share/icu` alone reproduces the segfault under `sandbox-exec`.  The
  Nix sandbox does not allow that path, and requesting it as an impure host
  dependency is refused: "requested impure path '/usr/share/icu', but it was
  not in allowed-impure-host-deps" (run 49094873204).
- Fix: disable `test_get_dumpcap_interface_parameter` on Darwin in pyshark
  (`sbwire/fix.patch`).  With it, pyshark, dissect-cobaltstrike and
  python-roborock pass with `sandbox = true`, and pyshark passes with
  `sandbox = false` (run 49096858553).

Runs: 48879297984 (master triage), 48955754107, 49042361133, 49072458599,
49074882017 (diagnosis), 49094873204 (impure host dependency), 49096858553
(fixed).
