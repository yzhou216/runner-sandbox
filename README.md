# cc-switch-cli: upstream fixes for the three darwin test failures of nixpkgs PR 598884, tested on macOS and GNU/Linux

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
- 48882050607 (87c65b6), nix with the corrected hash: queued since
  2026-12-11 21:43 UTC behind 64 queued macOS jobs of other sessions; no
  result when this was written.

## Outcome

Both fixes pass with plain cargo on macOS and GNU/Linux, and the config
directory fix turns the macOS failure into a pass.  The build of the Nixpkgs
package with `sandbox = true` on aarch64-darwin has no result yet.
