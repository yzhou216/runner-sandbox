<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# rv64_emu: split into small files, and its fold into master

This session checked 12 commits of
[yzhou216/rv64_emu](https://github.com/yzhou216/rv64_emu) on top of master
`22c296f9c7db2c39df2e05cd994f353a5e6309bc`.  They build each object next
to its source, split the harness into `src/harness` and the cache into
lookup, report and geometry files, read the test program arguments with
`strtol()`, move `agree.sh` to `tests`, and tidy the assembly comments,
prototypes and `.gitignore`.  The commits were not public yet, so they
travelled as [check/series.bundle](check/series.bundle), tip
`fea15224e081184fcf501c8718ac7370a4bfe099`.

[check/check-commits.sh](check/check-commits.sh) ran `nix flake check` on
every commit, counted the warnings in the Nix build log, and ran
`make check` in the development shell of each commit under
`qemu-riscv64`.  The last commit also ran `nix flake check` on aarch64,
and its binary ran `tests/agree.sh` and `tests/run.sh` on a RISE riscv64
runner without QEMU.

## Runs

| Run | Runners | Result |
|-----|---------|--------|
| [46600749610](https://github.com/yzhou216/runner-sandbox/actions/runs/46600749610) | `ubuntu-latest`, `ubuntu-24.04-arm`, `ubuntu-24.04-riscv` | Passed |
| [46604298042](https://github.com/yzhou216/runner-sandbox/actions/runs/46604298042) | `ubuntu-latest`, `ubuntu-24.04-arm`, `ubuntu-24.04-riscv` | Passed |

## Outcome

All 12 commits passed both checks with no warnings: 410 golden cases up to
the commit that switches to `strtol()`, 416 from it on, and 14 agree cases
each.  The `.gitignore` commit changes no input of the test checks, so Nix
reused their results from the commit before it.  On aarch64 the last
commit passed `nix flake check`, and natively on riscv64 it passed all 416
golden cases and 14 agree cases, so the golden output does not depend on
QEMU.

## Fold

The 12 commits were then folded into the 2026 commits of master whose
subjects cover them, from `d932b1a` (the flake) to `22c296f` (getopt),
while the 2024 commits kept their hashes.
[check/fold.bundle](check/fold.bundle) holds the 18 rewritten commits,
tip `257e910ec6c6301ea78eaf316ea0f51c0772625d`, whose tree equals the tip
above.  Run 46604298042 passed `nix flake check` and `make check` on each
of them with no warnings, with 371 to 416 golden cases as the history
adds them; commits without a check target only built.  The rewritten
commits from the CI commit on also passed the CI of rv64_emu itself on
temporary branches, after one rerun each for two jobs whose
`nothing-but-nix` step failed to download `rmz` with HTTP 618.  The fold
was force-pushed to master of rv64_emu from the laptop.
