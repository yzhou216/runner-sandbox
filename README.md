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

## The final GCC and the memory of the board

Both attempts of job 1 of 48472591854 died while they built the final GCC of
the stdenv, the second about 6 h in, near the end of its `gcc/` directory,
and left no log.  The probe 48582975978 shows why no log survives: a RISE
job runs in a Kubernetes pod of the BestEffort class, without a memory limit
or swap, and its container cgroup has `memory.oom.group` set, so when the
kernel kills any process of the job for lack of memory, it kills the whole
container, the runner included; the kubelet also evicts BestEffort pods
first under memory or disk pressure.

The final GCC differs from xgcc in `--enable-lto`: at the end of `gcc/` it
links four compilers proper (cc1, cc1plus, lto1 and lto-dump), each from
most of the compiler and with debug information, and `-j4` links them at
once, where xgcc links two.  GCC has `--enable-link-serialization` for
hosts with limited memory, which links them one at a time; the fork applies
it on RISC-V hosts when LTO is on.

To check this, every native job now runs `mb/monitor.sh` in the background:
it records memory and disk use every 30 seconds into `monitor.log` (in
`logs-native-<n>`) and copies the peaks and the last 120 lines every 5
minutes into a check run named `<workflow> memory native <n> attempt <a>`
on the commit, which outlives a runner that dies.  The job also clears
`memory.oom.group`, so that the kernel kills only the process it picks and
the runner reports the failure.  48584010571 builds the stdenv of a31a81a,
without link serialization, next to 48584010456 with it.

The monitor confirmed it.  In 48584010456, with link serialization, one
`ld` at a time grew to about 2 GB and then, at the end of each link, to
4.0 to 4.6 GB (22:01 to 22:09 UTC), with at least 10 GB still available.
In 48584010571, without it, four `ld` ran at once from 21:59, each at
1.7 to 2.0 GB and growing, and MemAvailable fell to 7.0 GB by 22:09; the job
then lost its runner before the next copy at 22:14, as the earlier attempts
did.  Four links that each peak at about 4.5 GB do not fit in 15.7 GiB.
Clearing `memory.oom.group` (the job log shows it at 0) did not keep the
runner alive, so the whole pod was lost, most likely evicted by the kubelet
under memory pressure; the log of a lost job does not say.

```sh
gh api "repos/$repo/commits/<sha>/check-runs" \
  -q '.check_runs[] | select(.name | test("memory")) | .name, .output.summary, .output.text'
```

## Outcome

At b1b97cf, the riscv64-linux stdenv (`01jhhcsd...-stdenv-linux.drv`) and
hello (`ni8xdaqv...-hello-2.12.3.drv`) built natively on RISE from the
hex0 seed through minimal-bootstrap, without bootstrap-files, in
48584010456, from caches that earlier native runs built
(`minimal-bootstrap.test` at the same derivation in 47969271052, xgcc in
48366621315).  The stdenv closure holds no bootstrap-tools.

## Still running

When this session stopped (11:10 UTC on Dec 11), job 2 of 48584010456 was
still building the extras milestone (`jq`, `ninja`, `python3Minimal`: 122
derivations with cmake-minimal, python3, perl, openssl, tcl, expect and
dejagnu), to be followed by `pkgsMusl.stdenv`.  It builds until 02:50 UTC on
Dec 12, and job 3 carries on from 03:40.  Check it with:

```sh
repo=yzhou216/runner-sandbox
gh run view 48584010456 -R "$repo"
gh run download 48584010456 -R "$repo" -n logs-native-2 -D logs
gh api "repos/$repo/commits/658a768/check-runs" \
  -q '.check_runs[] | select(.name | test("memory")) | .name, .output.summary'
```

The check run of the control 48584010571 stays `in_progress`, as its runner
died before it could complete it.

## Left for later

- The extras and `pkgsMusl.stdenv`, from 48584010456.
- Attempt 1 of 48472591854 died 1 h 10 min into the final GCC with a glibc
  assertion in the runner, long before the links; it happened once, and its
  cause is unknown.
- The wait jobs still need a GitHub-hosted runner; when those queue, the
  chain waits with them.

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
| 48472591854 | a31a81a | from the cache of 48366621315, wait jobs on ubuntu-24.04-arm; attempt 1 of job 1 died at 06:32 in the final GCC, with no logs and the annotation "Fatal glibc error: pthread_mutex_lock.c:130 (___pthread_mutex_lock): assertion failed" from the runner, about 1 h 10 min into the final GCC, long before its links; cause unknown; attempt 2 (09:01) died the same way at 15:36, about 6 h into the final GCC: "The self-hosted runner lost communication with the server", no logs |
| 48582975978 | none | limits of a RISE job: BestEffort pod, no memory limit, no swap (`memory.swap.max` 0), `memory.oom.group` 1 on the container cgroup, 4 CPUs, 15.7 GiB, 82 GB of free disk on that node |
| 48584010456 | b1b97cf | from the cache of 48366621315, with link serialization and the monitor.  Job 1: the final GCC (17:00 to 22:56, 5 h 56 min, lowest MemAvailable 10.1 GB), the stdenv (00:41) and hello (00:45, its tests pass: 6 pass, 1 skip), then the extras until 02:50.  Job 2 from 03:40: extras, `pkgsMusl.stdenv`; running |
| 48584010571 | a31a81a | control without link serialization: at 21:59 the final GCC ran four `ld` at once, about 1.7 GB each and growing, with 8.2 GB available; the last record, at 22:09, had them at 1.9 to 2.0 GB and 7.0 GB available, and the job then lost its runner ("lost communication", no log), as attempt 2 of 48472591854 did |
| 48354925645 | none | the runtime token of a RISE job lasts 24 hours; the GitHub-hosted half was cancelled while queued |

## Fixes

Fork branch `minimal-bootstrap-riscv64-stdenv`, on `minimal-bootstrap-riscv64`
at a31a81a:

- b1b97cf `gcc: serialize the links of the compilers proper on RISC-V hosts
  with LTO`: `--enable-link-serialization` when the host is RISC-V and LTO
  is on.  See "The final GCC and the memory of the board".  xgcc, built
  with `--disable-lto`, keeps its derivation, so the chain keeps its cache;
  the x86_64-linux and i686-linux derivations of stdenv,
  `minimal-bootstrap.test` and hello stay those of a31a81a.
