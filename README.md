<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# GHC 6.2.2 bootstrap chain built natively on x86_64-freebsd in Nix 2.35's jail sandbox

The chain of nixpkgs#591060 (hugs, MicroHs, GHC 6.2.2) with its FreeBSD
port, yzhou216/nixpkgs `ghc-bootstrap-503150-freebsd` at ed369379, built
from Nixpkgs' FreeBSD bootstrap tools in FreeBSD virtual machines on
`ubuntu-24.04` runners.  Each job runs anyvm 0.7.7 directly (4 vCPUs, 14 GiB,
the Skylake-Client-v4 CPU model on Intel hosts) and builds for a set time,
then saves every store path as the artifact `nix-cache-<step>`; the next job
resumes from it (`.github/workflows/ghc-bootstrap-freebsd-sandboxed*.yml`,
`freebsd/build.sh`).  It continues the unsandboxed attempt of branch
`ghc-bootstrap/2026-12-07-freebsd`, whose builds saw the host's
`/usr/include` (run 47773996855, nixpkgs#547080).

## Nix with the sandbox

FreeBSD's port has Nix 2.32, which has no FreeBSD sandbox.  Nix 2.35 added
the jail sandbox, on by default, and an x86_64-freebsd build to the
traditional installer, which Nix's Hydra cross-compiles from x86_64-linux.
`build.sh` downloads `nix-2.35.6-x86_64-freebsd.tar.xz` from
releases.nixos.org, checks its SHA-256, and runs
`./install --daemon --no-channel-add --no-modify-profile`, which adds the
`nixbld` users and the rc.d service.  `nix.conf` gets `sandbox = true` and
`sandbox-fallback = false`, so a build that cannot get its jail fails instead
of running outside it.  Before the real build, `freebsd/sandbox-test.nix`
must find no `/usr/include`, `/usr/lib`, `/usr/local` or `/etc/rc.conf`, a
non-root build user, the host name `localhost`, `PWD=/build`, and no network.
It passed in every job:

```
sandbox test: uid 30001, host localhost, PWD /build, /bin/sh is 5.3.9(1)-release
```

## Runs

| Run | Release | Outcome |
| --- | --- | --- |
| 47799212935 | 15.1 | Step 1 (47 min): gnum4, gettext, bison and the other packages that failed unsandboxed now build.  libuv 1.53.0 fails `poll_nested_kqueue`, which blocks cmake and so LLVM.  Cancelled in step 2. |
| 47793594269 (earlier branch, 1cfd0f6) | 15.1 | The same installation, without the sandbox test.  Step 1 (277 min) built everything that does not need libuv (2330 paths); libuv failed `poll_nested_kqueue` the same way, and nothing else failed. |
| 47809345909, 47811884817 | 15.0, 15.1 | `upstream/kqueue-nonblock.c`: libuv's O_NONBLOCK sequence on a kqueue works on 15.0 and fails with ENOTTY on 15.1-RELEASE-p6.  The first run's expectation was wrong; the second passed. |
| 47809120349 | 15.0 | Step 1 (36 min), resumed from 47799212935: libuv passes its tests, and cmake, ninja and llvm-tblgen build.  Its cache kept 2061 of the 2349 paths in either cache (see below).  Cancelled before step 2. |
| 47816865904 | 15.0 | Resumed from both step 1 caches (2349 paths).  STATUS |

## Findings

- FreeBSD 15.1 cannot set O_NONBLOCK on a kqueue descriptor.  FreeBSD
  45fa340b10cd (D52721) sets the flag only when the file's `fo_ioctl`
  accepts FIONBIO, and `kqueue_ioctl()` rejects every command.  On 15.0 the
  flag was set anyway, so libuv's `uv_poll_init()` worked.  The fix belongs in
  the kernel; `upstream/` has the draft report, an untested patch, and a draft
  libuv issue.  The build uses 15.0, the release of Nixpkgs' FreeBSD package
  set (`release/15.0.0`).  Nixpkgs' libuv fails to build on 15.1 hosts until
  FreeBSD fixes this.
- `nix copy --all` exports only the paths in the local store, so a step that
  resumes from a binary cache drops the paths no build of it fetched: run
  47809120349 resumed from 2278 paths and saved 2061, 288 short of both
  caches together.  `build.sh` now starts
  `cache-out` as a copy of `cache-in`, and the first job can merge several
  caches (`FROM` in `freebsd/target.env`).
- The deadline stops builds in progress, which restart from the beginning in
  the next step.  Step 1 of run 47816865904 spent its last 40 minutes on the
  first of the three `llvm-21.1.8` builds of the stdenv bootstrap.  Steps of
  280 minutes waste less; a script that stops starting builds at a soft
  deadline would waste none.
- `gh run download` of the two step 1 caches (3.7 GB) took 8 minutes;
  `actions/download-artifact` within a run is faster.
- Nix 2.35.6 worked on AMD EPYC hosts with anyvm's CPU model and on an Intel
  host with Skylake-Client-v4 (run 47816865904), the model that run
  47769721480 of the earlier branch chose for 2.32.

## Files

- `freebsd/build.sh`, `freebsd/sandbox-test.nix`, `freebsd/target.env`: one
  step in the virtual machine
- `upstream/freebsd-kqueue-fionbio.md`, `upstream/freebsd-kqueue-fionbio.patch`:
  draft FreeBSD report and patch, not filed
- `upstream/libuv-poll-nested-kqueue.md`: draft libuv issue, not filed
- `upstream/kqueue-nonblock.c`: the reproducer
