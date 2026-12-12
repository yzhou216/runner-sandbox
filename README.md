# cc-switch-cli: upstream fixes for the three darwin test failures of nixpkgs PR 598884 pass in the darwin Nix sandbox

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Nixpkgs PR 598884 (cc-switch-cli 5.11.4, head e99fd9c) skips three tests on
Darwin.  Two upstream fixes, both on SaladDay/cc-switch-cli main b8b326f:

- SaladDay/cc-switch-cli#632 (cffefd0): `validate_config_dir` checks the path
  as given before resolving it, so `/tmp`, a symlink on macOS, gets the system
  directory error that `init_rejects_unsafe_config_dir` expects.
- SaladDay/cc-switch-cli#631 (a143fb1): the macOS `Immutable` test helper
  sets `UF_IMMUTABLE` with `libc::chflags` instead of running
  `/usr/bin/chflags`, which the Nix sandbox on Darwin cannot run.

`cc-switch-cli/cargo-test.sh` runs
`cargo test --lib -- config::tests:: database::tests:: mode::operation::tests::`
in the environment of upstream's `rust-ci.yml`, at b8b326f (`upstream`) or
with both fixes cherry-picked (`fixed`).  `cc-switch-cli/build.nix` builds the
Nixpkgs package without its three darwin skips, with the upstream PR 611 patch
at its correct hash, and with the two fixes (`fixed`) or without them
(`skips-removed`); `cc-switch-cli/nix-build.sh` runs it with
`sandbox = true`.

## Runs

- 48857035005 (e29685d), cargo:
  - `macos-latest`, upstream: 277 passed, `init_rejects_unsafe_config_dir`
    failed (`配置目录路径不能包含符号链接: /tmp`); both chflags tests pass
    outside the Nix sandbox.
  - `macos-latest`, fixed: 278 passed.
  - `ubuntu-latest`, fixed: 275 passed.
  - The nix jobs failed on `nix-build -L`, which `nix-build` does not accept.
- 48876645550 (cb0192e), nix: both variants failed before building because
  the hash of the PR 611 patch in Nixpkgs PR 598884 does not match.  Fetching
  it gives `sha256-izmIyb0nlP6V6+t7rwyJ1k4cn5fFujXhP9ArUgK/Nv0=` (also on
  x86_64-linux with substituters off).
- 48882050607 (87c65b6), nix with the corrected hash, `sandbox = true` on
  `macos-latest` (aarch64); queued about 2.5 hours behind 64 macOS jobs of
  other sessions:
  - skips-removed: failure.  `init_rejects_unsafe_config_dir` failed; the
    `Immutable` helper could not start `/usr/bin/chflags`
    (`Operation not permitted`), and its `Drop` panicked again during
    unwinding, so the lib test binary aborted with SIGABRT.
  - fixed: success.  All three tests pass; the lib target ran 4573 passed,
    2 ignored, 3 filtered out (the three remaining non-darwin skips).

## Outcome

With SaladDay/cc-switch-cli#631 and #632, the Nixpkgs package builds and
passes its checks on aarch64-darwin with `sandbox = true` and without its
three darwin skips.  Plain cargo on macOS and GNU/Linux passes too.
