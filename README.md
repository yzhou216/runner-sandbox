<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# xnulinux: fki.ko refusing LPA2 and S1PIE hosts, and upstream HEAD's free collection

[AFK-surf/xnulinux](https://github.com/AFK-surf/xnulinux) at 88decfe and the
fix on [yzhou216/xnulinux](https://github.com/yzhou216/xnulinux)
`fix/fki-lpa2-s1pie` (4035bd8), which makes `fki_arch_init()` refuse a kernel
with TCR_EL1.DS (FEAT_LPA2) and a CPU with TCR2_EL1.PIE (FEAT_S1PIE).  It
follows up [xnulinux/2026-11-26-package](../../tree/xnulinux/2026-11-26-package).

[.github/workflows/xnulinux-upstream.yml](.github/workflows/xnulinux-upstream.yml):

- `modules` (`ubuntu-24.04-arm`): the fix's `fki.ko` and `xnu.ko` against
  Ubuntu 24.04's 6.8, 6.11, 6.14, 6.17 and 7.0 headers, as upstream's
  `modules-kernels.yml` does, and the fixed `fki.ko` loaded on the runner.
- `kc` (`ubuntu-24.04-arm`): HEAD's `vm-xnu-build.sh` and
  `free-kc/build.sh`, with no other script and no Apple kernelcache.
- `boot` (`ubuntu-24.04-arm`, three jobs): a NixOS VM on Linux 7.3.8
  ([xnulinux/vm.nix](xnulinux/vm.nix)) under QEMU TCG, running
  [xnulinux/check.sh](xnulinux/check.sh) with HEAD's and the fix's modules,
  the `kc` job's collection and the PureDarwin disk from run 45913719742.

## Outcome

Run 49096859819 passed every job.

- `-cpu max,pauth-impdef=on` (dmesg: LPA2 and S1PIE): the fixed `fki.ko`
  refuses with "this kernel uses 52-bit addresses (FEAT_LPA2)"; HEAD's loads,
  and its `xnu.ko` stops at "no L1 table for the top window".
- the same with `arm64.nolva` (S1PIE alone): the fixed `fki.ko` refuses with
  "stage 1 permission indirection (FEAT_S1PIE) is on"; HEAD's `xnu.ko` oopses
  in `macho_copy` on "kernel write to read-only memory at virtual address
  fffffff007004000".
- `-cpu neoverse-n2,pauth-impdef=on`: the fixed modules boot PureDarwin to
  its shell in 23 s, which answers `uname -a` on `/dev/xnu-chan0` and halts.
- HEAD's free collection builds without Apple's kernelcache:
  `vm-xnu-rebuild.sh` now writes the kernel's slots with
  `free-kc/kernel-slots.py` and links the kernel again.
- Linux 7.3.8 warns once during the n2 boot: "Unexpected DAIF value: 0x3c0
  (expected 0xc0)" in `__switch_to`, from the insmod thread XNU runs in.

Runs 49075734310 and 49094917186 failed on this branch's own mistakes: a
read-only shared directory, then `sh` missing from the check's PATH and the
console that HEAD moved from `console_in=` to `/dev/xnu-chan0`.
