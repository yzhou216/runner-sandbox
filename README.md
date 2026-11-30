<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# rustup of nixpkgs before and after nixpkgs#593462: toolchains after garbage collection of the installing rustup

[NixOS/nixpkgs#593462](https://github.com/NixOS/nixpkgs/pull/593462) makes
rustup patch toolchains to use symlinks in `lib/rustlib/nix-support` instead
of store paths, and makes it retarget them whenever it runs a binary, for
[#473661](https://github.com/NixOS/nixpkgs/issues/473661) and
[#281604](https://github.com/NixOS/nixpkgs/issues/281604).

`rustup/run.sh` builds rustup of nixpkgs at a revision twice (r1, and r2
through `rustup/second.nix` with another store path), installs stable with
r1, switches to r2, deletes r1 from the store, and uses the toolchain again,
linking through the toolchain's `gcc-ld/ld.lld` on both architectures.  The
pr variant then breaks the symlinks and checks that the next proxy call
repairs them, tries the repair in a toolchain directory the user cannot
write to, and both variants move `RUSTUP_HOME`.  `results/summary.tsv` of
each artifact lists every check with the expected and actual outcome.

- master: `2786a2a72088ecf32aea5b3ec52099e6a7cff78f`, the parent of the pull
  request
- pr: `0c996b5c09f5c26fc96a53c33483c936e298aedd`, its head

## Outcome

Run [46385805399](https://github.com/yzhou216/runner-sandbox/actions/runs/46385805399),
on `ubuntu-latest` and `ubuntu-24.04-arm`, all four jobs green (every check
as expected):

- master reproduces #473661 on both architectures: after r1 is deleted,
  linking fails with `.../rustup-1.29.3/nix-support/ld-wrapper.sh: No such
  file or directory`.  Interpreters and `RUNPATH`s point at store paths.
- pr builds with its test suite on both architectures (128 and 491 tests
  pass).  The toolchain holds no store path, and after r1 is deleted hello
  builds through `ld.lld`, and `cargo clippy` runs.
- pr: dangling symlinks make direct calls of toolchain binaries fail
  (`cannot execute: required file not found`) until the next proxy call,
  which repairs them.
- pr: when the symlink differs from what this rustup wants but still works,
  and the directory is read-only, the proxy fails with `error: failed to
  update ".../nix-support/ld.so": Permission denied (os error 13)`, while
  the direct call works.
- Moved `RUSTUP_HOME`: on master `rustc -vV` still works (only `ld.lld`
  breaks, as in #514695); on pr `rustc` fails with `No such file or
  directory`, as every interpreter points into the old location.

`nix-store --delete` refused to delete r1 as still alive, although it had no
roots, no referrers but itself, and no process held it, so the script
deletes it with `--ignore-liveness`.

Earlier runs: 46383894821 (cancelled; r1 was never deleted, so the checks
after it proved nothing), 46385662609 (cancelled by the next push).
