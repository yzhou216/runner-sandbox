<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

Target: codeberg.org/aleksi/tinycc, base branch aarch64 (29ff4ffc), from a fork branch holding patches/tinycc-aleksi/.

Title: arm64-asm: pad code to an alignment with NOPs

Body:

Alignment padding in an executable section is filled with zeros, which don't decode to an instruction on AArch64.  musl falls through such padding in memcpy and memset, so this pads with NOPs, as GNU as does.  It covers .align, .balign and .p2align without a fill value, in executable sections, when the offset is a multiple of 4.

mob already has this as gen_fill_nops, so the change is only for this branch.

Testing

On ubuntu-24.04-arm (run 49075806550), base and patched.  `make test` exits 0 in both.  The assembler check assembles this file with tcc and with GNU as and diffs the disassembly:

    .text
    nop
    .p2align 4
    ret
    .balign 16
    ret

Base fails (the padding is zeros), patched matches GNU as.  The first version of this patch missed .balign, which this check caught.

The branch doesn't build with the GCC of ubuntu-24.04 as is.  arm64-asm.c calls assert without including assert.h, so linking tcc fails, and tccrun.c needs _GNU_SOURCE for environ.  The run builds with `--extra-cflags="-Wall -O2 -include assert.h -D_GNU_SOURCE"`.  The run is on branch minimal-bootstrap/2026-12-12-aleksi-prs of <https://github.com/yzhou216/runner-sandbox>.
