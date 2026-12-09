<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# mescc-tools: hex2 word mode for AArch64

Series: `patches/mescc-tools/0001-hex2-Use-word-mode-for-AArch64.patch`
(one patch, against mescc-tools master e87ce28).

## Submission route

The README of mescc-tools names three ways:

- a pull request at https://github.com/oriansj/mescc-tools (the mirror at
  https://gitlab.com/janneke/mescc-tools also accepts them),
- a patch sent by email to Jeremiah Orians (address in the README),
- the #bootstrappable channel on libera.chat.

Suggested: the GitHub pull request, with the cover letter below as its
description.  The project has no written policy on contributions made with
LLM assistance (README, HACKING, no CONTRIBUTING file), so nothing needs
to be disclosed; the user decides.

## Cover letter

Subject: hex2: use word mode for AArch64

The AArch64 backend of GNU Mes (the wip-aarch64 branch by Aleksi
Hannula) encodes the register and immediate fields of an instruction as
words, written ".xxxxxxxx", that hex2 merges into the instruction which
follows.  RISC-V does the same and hex2 enables its word mode for
RISC-V only.  For AArch64 every word comes out as four separate bytes,
so the generated code is wrong and the first instruction after such a
word traps.

The patch turns word mode on for AARCH64 as well.  M2-Planet does not
emit these words for AArch64, and its output links to the same bytes in
word mode.  It also adds test14, a program for aarch64-linux that exits
with status 42 and is written with such words.  The test builds on every
host and runs when the host is aarch64-linux.

Tested with "make test" at e87ce28 with and without the patch, and by
linking and running a word-mode program by hand.  Results below.

Credits: the word mode of hex2 is by Jeremiah Orians and Andrius
Štikonas, written for RISC-V; the AArch64 words are from the Mes AArch64
port of Aleksi Hannula.

## Test results

Run on GitHub Actions, workflow `upstream-mescc-tools.yml` of the sandbox
branch, run 48368582009 (head 6130eb9; the patch is unchanged since).

| host | variant | make test | AArch64 word program |
|---|---|---|---|
| ubuntu-24.04 (amd64) | base | exit 0 | not run |
| ubuntu-24.04 (amd64) | patched | exit 0 | not run |
| ubuntu-24.04-arm | base | exit 0 | SIGILL (exit 132) |
| ubuntu-24.04-arm | patched | exit 0 | exit 42 |
| ubuntu-24.04-riscv (RISE) | base | exit 2 | not run |
| ubuntu-24.04-riscv (RISE) | patched | exit 2 | not run |

On riscv64 `make test` stops in the Kaem tests (Kaem/makefile:36), in
both variants, so the failure is not caused by the patch; test14 is
built there but its run is skipped.
