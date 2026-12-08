<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# SBCL bootstrapped from ECL instead of SBCL binaries on i686-linux and armv7l-linux (Nixpkgs)

Nixpkgs builds SBCL with ECL on x86_64-linux, aarch64-linux and Darwin, but
keeps SBCL binaries from SourceForge (`bootstrapBinaries`) for i686-linux,
armv7l/armv6l-linux, x86_64-freebsd and x86_64-solaris.  Those entries
predate ECL as the bootstrap: they come from the CLISP era
(nixpkgs ea02d8a9a517, 2023), and the switch to ECL (fe9531e8e058, 2024)
dropped only x86_64-darwin.  This session tested which entries ECL can
replace.  `sbcl-bootstrap/target.env` names the yzhou216/nixpkgs commits.

## Result

The fork branch `sbcl-bootstrap-ecl` (c539ba05) has three commits on
NixOS/nixpkgs 195077c3:

1. `sbcl: enable mark-region gc only on x86_64 and aarch64`.
   `pkgsi686Linux.sbcl` did not build on master with either bootstrap:
   SBCL rejects `--with-mark-region-gc` on x86 ("mark-region is not
   supported on selected architecture", run 47967307557, job `i686 old
   sbcl`).
2. `ecl: fix (expt 2 29) on 32-bit platforms`.  ECL's
   `cmpc-inl-sysfun.lsp` inlines `(expt 2 n)` for n in `(integer 0 29)` as
   a fixnum `1<<n`, but fixnums have 30 bits on 32-bit platforms, so
   `(expt 2 29)` boxes as -2^29.  SBCL's `sb-xc:expt` is an inline wrapper
   around `cl:expt`, so the dynamic space size `(expt 2 29)` turns negative
   and genesis fails: "Space bounds look bad: DYNAMIC =
   9000000..-17000000" on i686 (run 47968688928, all three versions) and
   "4F000000..2F000000" on armv7l (run 47968908123, job `armv7l new`).  The
   patch lowers the bound to 28, only on 32-bit platforms.  Upstream
   develop and master still have the bug; `drafts/ecl-issue.md` is an
   unposted report.
3. `sbcl: bootstrap with ecl on i686-linux`.

`sbcl`, `sbcl_2_4_6` and `sbcl_2_6_8` for x86_64-linux, aarch64-linux,
aarch64-darwin, x86_64-freebsd and armv7l-linux, and `ecl` for all of them
but armv7l, instantiate to the same derivations as on master.

## Runs

| Run | What | Outcome |
| --- | --- | --- |
| 47967307557 | i686, master (binary) and unpatched ECL; AArch32 probe | binary: mark-region error; ECL jobs cancelled; `ubuntu-24.04-arm` (Neoverse-N2) ran an `arm32v7/busybox` container natively |
| 47968688928 | i686 with the GC fix: binary vs unpatched ECL | binary passes (12 min); ECL fails genesis for 2.4.6, 2.6.8, 2.6.9 |
| 47971630213 | ECL arithmetic probe, first version | i686 ECL right on plain `expt`, constants, `compile-file` (the inline path was not probed yet) |
| 47973784717 | ECL probe with SBCL's inline `expt` wrapper | unpatched i686: `(wrapped-expt 2 29)` and `(expt 2 n)` with n declared `(integer 0 29)` give -536870912; patched i686 and x86_64: all right |
| 47973784707 | i686 with the GC fix: binary vs patched ECL | all pass: ECL-built `sbcl` 2.6.9 (28 min with checks), `sbcl_2_6_8` (28 min), `sbcl_2_4_6` (26 min); `sbcl --version`, a compiled function, alexandria, cl-ppcre, cffi, `sbcl.tests` (iolib, stumpwm) and `withPackages` loading them; job `compare` fails because 2 of 1516 files differ (`lib/sbcl/sbcl.core`, `lib/sbcl/contrib/sb-manual.fasl`); everything else, the runtime included, is identical |
| 47968688903 | armv7l, first try | Nix needs `extra-system-features = gccarch-armv7-a` |
| 47968908123 | armv7l native in AArch32: binary vs unpatched ECL | stdenv from bootstrap tools in 80 min; binary: the SBCL 1.2.14 armhf binary cannot run ("required file not found": `bootstrap.nix` skips patchelf on Aarch32), so armv7l SBCL is broken on master too; ECL: same genesis failure as i686 |
| 47973784889 | armv7l with patched ECL (`sbcl-bootstrap-ecl-32bit-armv7l`) | first attempt landed on an arm runner without AArch32 ("cannot set 32-bit personality"); the rerun was still in its `sbcl` step at 06:53 UTC |
| 48005724841 | `nix-build --check` of both i686 bootstraps, to see whether `sbcl.core` and `sb-manual.fasl` differ between any two builds | still running at 06:53 UTC |

## Not tested

- armv6l-linux: the Neoverse-N2 runs Armv8 AArch32 code, which does not
  prove that a build runs on Armv6 hardware, and it needs a stdenv of its
  own.
- x86_64-freebsd: Nixpkgs' FreeBSD stdenv builds LLVM and Clang three times
  from source (session `ghc-bootstrap/2026-12-07-freebsd-sandboxed`: 100
  minutes for one LLVM on 4 vCPUs).
- x86_64-solaris: no runner.

## Notes

- Some `ubuntu-24.04-arm` runners run AArch32 code natively and some do
  not; Nix then fails with "cannot set 32-bit personality".  Building
  armv7l-linux also needs `extra-platforms = armv7l-linux` and
  `extra-system-features = gccarch-armv7-a`.
- `drafts/nixpkgs-pr.md` is the PR description draft.
