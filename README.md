<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mes and TinyCC patches rebased onto Aleksi Hannula's aarch64 branches, with checks

Session branch `minimal-bootstrap/2026-12-12-aleksi-prs`.  Nothing was
pushed to Codeberg, no fork was made and no PR was opened.

## Branch heads on 2026-12-12

- Mes: the branch is `wip-aarch64` of codeberg.org/mes/mes (not of
  aleksi/mes), head dc0fcdb4 (2026-08-18), unchanged.  aleksi/mes has an
  older `aarch64` (63d88faf, 2026-02-18) and `bugfixes`; the patches do
  not apply to `aarch64` (conflict in the first one).
- TinyCC: codeberg.org/aleksi/tinycc, branch `aarch64`, head 29ff4ffc
  (2026-01-30), unchanged; it is the only branch.
- None of the five fixes is in either branch.  Both repos have pull
  requests enabled and have never had one.

## Layout

- `patches/mes-wip-aarch64/` (4): `git format-patch` output on
  wip-aarch64, committer Yiyu Zhou.
- `patches/tinycc-aleksi/` (1): on aleksi/tinycc `aarch64`.  The earlier
  version handled `.align` and `.p2align` only; this one adds `.balign`.
- `patches/mescc-tools/` (1): hex2 word mode, needed by the Mes build.
- `drafts/mes-pr.md`, `drafts/tinycc-pr.md`: PR titles and bodies.
- `ci/mes-aarch64.sh`, `ci/tinycc-aleksi.sh`, workflows
  `minimal-bootstrap-aleksi-*.yml`.

## Results

- Mes, run 49075390039 (ubuntu-24.04-arm): wip-aarch64 stops in build.sh
  at the HEX2 step of the exit-42 test, base and patched.  The patches
  apply.  No aarch64 `make check`.
- TinyCC, run 49075806550 (ubuntu-24.04-arm): `make test` exit 0 in
  base and patched; the NOP padding check against GNU as fails on base
  and passes patched.  Run 49075653849 had the `.balign` bug and failed
  the check.  The branch needs `-include assert.h -D_GNU_SOURCE` to
  build with GCC.
- The Mes patches' own evidence is in the 2026-12-09 branch: amd64 and
  riscv64 `make check` (48427532839) and the io tests, where base fails
  90-lstat and 90-utime on riscv64 (48468008849).
