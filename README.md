<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs minimal-bootstrap: verification of the reproducibility fixes of bash, gcc-cxx and python

This session verifies three fixes of the fork branch
`yzhou216/nixpkgs` `minimal-bootstrap-reproducibility` (head 51985021f108,
three commits on 35a696d567ee, the merge base of upstream `master` and
`staging`).  The fixes follow from the differences that the session
`minimal-bootstrap/2026-12-09-aarch64-repro` found in runs 48374509395,
48449079320 and 48513642031.

| derivation | cause | fix |
| --- | --- | --- |
| `gcc-cxx-4.6.4` | libtool 2.2.7a links a convenience library in the order of `find`, which depends on the file system | patch `ltmain.sh` to sort, as libtool 2.4 does |
| `python-3.14.6` | `__DATE__` and `__TIME__` in the build information | `SOURCE_DATE_EPOCH=315532800` |
| `bash-5.3` | `builtins/psize.sh` reads its result before `psize.aux` has written it when the shell is bash 2.05b | `pipesize.h` with 65536 |

## Runs

| Run | Workflow | Result |
| --- | --- | --- |
| 48983123491 | first version, all jobs | superseded; its python jobs passed their rebuilds at head 804b03f2a5a1 |
| 49012559248 | python | x86_64-linux and aarch64-linux: two rebuilds of the fixed Python identical; the unfixed build differs from the fixed one by the date and, on x86_64-linux, by the store paths of its inputs |
| 49045187479 | bash and gcc-cxx | bash: three rebuilds identical (4, 1 under load and 2 cores), fixed output equal to the runner-built unfixed output; gcc-cxx: fixed identical on ext4 and tmpfs build directories, unfixed differs (72 lines of `ar t` differ) |
| 49045187446 | pipe size probe | the cause of the bash difference, see below |
| 49044575758 | pipe size probe | same, earlier head |
| 49045187567 | chain | the 81 derivations of `minimal-bootstrap.test` that differ from the unfixed tree, built and rebuilt on x86_64-linux: all 81 identical |

Runs that failed on the way (runner lost at 5 minutes or hung probes) are not
listed: 49014549961, 49015614744, 49017615257, 49020477415, 49042325359 and
49042707381.  The workflows were split into one file per topic to rerun a part
without cancelling the others.

## What the runs show

- The unfixed bash on cache.nixos.org has `cmp $0x200,%rax` in
  `here_document_to_fd`, the bash built on a runner has `cmp $0x10000,%rax`.
  The fixed bash equals the runner-built one except for the hash of its store
  path.
- `psize.sh` run by bash 2.05b in the build environment printed 512 in 0 to 35
  of 40 runs, depending on the runner.  The file with the result was empty when
  tested right after the pipeline and held 65536 a second later, and the trace
  of the probe program showed that it had started and installed its handler in
  every run.  Busy loops on the runner made no clear difference.
- gcc-cxx: libtool 2.2.7a of GCC 4.6.4 lists the members with `find` at
  `ltmain.sh` line 2935.  libtool 2.4.6 pipes the list through `sort`.
- python: the unfixed x86_64-linux Python differs from the fixed one also in
  files that mention the store paths of its inputs, since the fixed tree has a
  different GCC 4.6.4.  On aarch64-linux, where the GCC chain is not changed,
  only `bin/python3.14` differs (34 bytes).

## Rebuild impact

Counted with `nix-instantiate` on the closure of `stdenv` at head 51985021f108
against 35a696d567ee:

| system | derivations | changed |
| --- | --- | --- |
| x86_64-linux | 578 | 201 |
| i686-linux | 578 | 201 |
| aarch64-linux, riscv64-linux, armv7l-linux, powerpc64le-linux, aarch64-darwin, x86_64-freebsd | 186, 196, 184, 186, 516, 712 | 0 |

The closure of `minimal-bootstrap.test` has 398 derivations on x86_64-linux and
i686-linux, 81 of them changed.

## Files

- `pr/title.txt`, `pr/body.md`: text of the pull request, not opened.
- `upstream/bash-psize-pipeline-race.md`: draft report for bug-bash, not sent.
- `verify/`: scripts and `probe.nix` of the runs.
