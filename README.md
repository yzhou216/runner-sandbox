<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs riscv64-linux stdenv and hello from hex0, natively on RISE

This session carries the native riscv64-linux full-source bootstrap of
Nixpkgs from `minimal-bootstrap.test` on to the stdenv, `hello`, and then
`jq`, `ninja`, `python3Minimal` and `pkgsMusl.stdenv`, without
bootstrap-files.  It continues session `minimal-bootstrap/2026-12-07-riscv64`,
whose README describes the earlier fixes, the layout of `mb/` and the QEMU
route; the machinery is copied from there.  Nixpkgs comes from the fork
branch `minimal-bootstrap-riscv64-stdenv` of yzhou216/nixpkgs, cut from
`minimal-bootstrap-riscv64` at a31a81a.

## Runners

- `ubuntu-24.04-riscv` (RISE, `scaleway-em-rv1`: 4 cores, 15 GiB): the jobs
  `native-<n>`.  RISE loses the jobs it runs every day at about 03:10 to
  03:30 UTC.
- `ubuntu-24.04-arm`: the `native-wait-<n>` jobs that sit out that outage.
  They ran on `ubuntu-24.04` at first, but on Dec 10 every amd64 job of the
  repository sat queued for hours while arm64 jobs ran.

## Why the GCC of the stdenv never finished

Run 47923059199 of the earlier session built natively through
`minimal-bootstrap.test` and then started `xgcc-16.2.0`, the first GCC of the
stdenv, in four jobs in a row (5 to 8), each of which ran out of time and
uploaded the same 41 KB increment.  Run 47969271052 stopped the same way.

- Every job got the same board (4 cores, 15 GiB), built with `-j4`
  (`cores = 4`), and reached xgcc after about 13 minutes of downloads and
  substitution.
- gcc-latest of minimal-bootstrap compiles GCC with `-O1` and took 2 h 43 min
  for its `gcc` derivation (the `gcc/` directory; libgcc and libstdc++ are
  separate derivations).  xgcc is the ordinary Nixpkgs GCC: `-g -O2`,
  `--disable-bootstrap` (there is no `profiledCompiler` on riscv64, as on
  aarch64), C and C++, and it builds libgcc and libstdc++ in the same
  derivation.  After 5 h 16 min of job 5 it was compiling `insn-recog-8.cc`,
  the 1005th compile of `gcc/`, a point that gcc-latest reached at its 999th
  compile, near its end.  So xgcc compiles about half as fast, as expected
  from `-g -O2` against `-O1`, and needs about 7 hours in all.
- The chain gave every job 330 minutes of building, the 6 hours that GitHub
  gives a job on a GitHub-hosted runner less time for the uploads.  RISE
  runners are self-hosted runners, whose jobs may run for 5 days, and a RISE
  pod may run for about 6 days.  The chain checkpoints only between
  derivations, so a derivation that needs more than 330 minutes started
  again in every job and never finished.

The configuration of xgcc is what the other platforms without
`profiledCompiler` use, so the fix is in the chain: `mb/gen-chain.sh` now
lets a native job build until 02:50 UTC, before the daily RISE outage, and
for at most 1380 minutes, as the `GITHUB_TOKEN` lasts at most 24 hours
(`timeout-minutes: 1430`).  A job that starts after the outage thus has
about 23 hours, enough for either GCC of the stdenv.  Each native job prints
In run 48366621315, job 1 built xgcc in 6 h 25 min (18:09 to 00:34 UTC),
then the glibc 2.44 of the stdenv and the tools of stages 3 and 4, and
stopped at 02:50.  when its `ACTIONS_RUNTIME_TOKEN`, which uploads the artifacts, expires.  The
probe `minimal-bootstrap-riscv64-token-probe.yml` (run 48354925645) showed
on RISE that it is issued when the job starts and lasts 24 hours.

Job 4 of 47969271052 also hung for 28 minutes in "Post checkout nixpkgs"
after its last upload and hit its 355-minute timeout, so it ended
`cancelled` and the chain stopped although its state was `more`.  The
`native-wait-<n>` jobs now run on `always() && state == 'more'`, so a job
that times out after setting its state still hands on.

## Checking and resuming

```sh
repo=yzhou216/runner-sandbox
gh run view <run> -R "$repo"
gh run download <run> -R "$repo" -n logs-native-1 -D logs
```

To carry on from a run that stopped, or to build a new Nixpkgs revision from
its cache, write the workflow again under a new file name (a push of the same
file cancels its running chain) and push it:

```sh
rev=$(git -C <nixpkgs> rev-parse <commit>)
JOBS=native FROM_NATIVE=<run> SEGMENTS=4 bash mb/gen-chain.sh \
  .github/workflows/<name>.yml <name> "$rev" mb/milestones-riscv64.txt
actionlint .github/workflows/<name>.yml
```

## Runs

| Run | Nixpkgs | Result |
| --- | --- | --- |
| 48353908938 | a31a81a | failed in `prune.sh`: `nix-instantiate` prints jq as `<drv>!bin`, which `nix-store -qR` rejects; fixed by stripping the output name |
| 48366621315 | a31a81a | from the cache of 47969271052; job 1: xgcc (6 h 25 min), glibc 2.44 and stage 3 and 4 tools; `native wait 1` (ubuntu-24.04) then sat queued from 02:52 to 04:49, as did every amd64 job of the repository (some for 18 hours), while arm64 jobs ran; cancelled (force-cancel) |
| 48472591854 | a31a81a | from the cache of 48366621315, wait jobs on ubuntu-24.04-arm; attempt 1 of job 1 died at 06:32 in the final GCC, with no logs, on a runner fault ("Fatal glibc error: pthread_mutex_lock.c:130 (___pthread_mutex_lock): assertion failed" in the runner); attempt 2 from 09:01: the final GCC, the stdenv, hello, extras; running |
| 48354925645 | none | the runtime token of a RISE job lasts 24 hours; the GitHub-hosted half was cancelled while queued |

## Fixes

Fork branch `minimal-bootstrap-riscv64-stdenv`, on `minimal-bootstrap-riscv64`
at a31a81a.  None yet.
