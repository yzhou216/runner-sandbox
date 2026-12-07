<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Nixpkgs aarch64-linux stdenv bootstrapped natively from the hex0 seed

This session builds the full-source bootstrap chain of Nixpkgs
(`pkgs/os-specific/linux/minimal-bootstrap`: hex0 seed, stage0-posix,
GNU Mes, MesCC, TinyCC, musl, GCC 4.7, GCC 10, GCC 16, glibc) natively on
`ubuntu-24.04-arm`, from the fork branch `minimal-bootstrap-aarch64` of
`yzhou216/nixpkgs`, then hooks it into the aarch64-linux `stdenv` (glibc
and musl) and builds packages on it.  It builds on the earlier aarch64
work of Aleksi Hannula (Gskartwii): the AArch64 branches of
tinycc-bootstrappable and TinyCC, and the draft port of the Nixpkgs side.

The workflow `.github/workflows/minimal-bootstrap-aarch64.yml` has two
jobs:

- `aarch64` (`ubuntu-24.04-arm`) builds the attributes in `ATTRS` with
  `nix build --keep-going` through `mb/build.sh`, and uploads every new
  store path as the artifact `nix-cache-aarch64`, plus the logs as
  `logs-aarch64`.  With `FROM_AARCH64` set to a run ID, it starts from that
  run's cache.  Its step `run the packages` runs the packages built on the
  new stdenv and checks that neither `hello` nor `stdenv` keeps a
  reference to the bootstrap chain.
- `x86` (`ubuntu-latest`) checks that the branch leaves the x86_64-linux
  and i686-linux `stdenv`, `minimal-bootstrap.test`, `hello` and
  `pkgsMusl.stdenv` derivations of master (`BASE`) unchanged, and
  realises the first two from cache.nixos.org.

`patches/` holds upstream-ready patches and cover letters for Mes,
mescc-tools and TinyCC.  They are drafts and were not sent anywhere.
They keep the licenses of their projects, as `REUSE.toml` records.

## Runs

| Run | Sandbox commit | Outcome |
| --- | --- | --- |
| 47802185124 | 96d013f | evaluation failed (first attempt) |
| 47802286768 | 3910d42 | M2-Planet failed on the GC draft of Mes |
| 47803734629 | 49bede4 | Mes and tinycc-bootstrappable built; tinycc-mes failed in the assembler (`svc`, `fp`) |
| 47806673503 | a9c8cff | cancelled |
| 47807033903 | ee7e851 | full MesCC switch fix: boot0 segfaulted |
| 47812928408 | d456346 | end-only switch fix: up to tinycc-musl, gawk, diffutils, gnumake-musl and xz built; coreutils-musl failed with "memory full (ifdef)"; x86 job passed |
| 47821568229 | 58f3d42 | cancelled, superseded |
| 47822169275 | c0f8250 | tinycc-mes-boot failed: "incompatible redefinition of 'wchar_t'" in the Mes C library |
| 47826738482 | 580ab6c | hung for three hours fetching the GCC 4.7 tarballs, so nothing past the fetch; interrupted at the deadline; x86 job passed |
| 47842989426 | a3dcd95 | everything up to binutils and gnumake-musl built, including coreutils-musl and bash; gcc4 failed at once (`tar --strip-components` in its prepare step); x86 job passed |
| 47861399038 | 9d24ff1 | from the cache of 47842989426: gcc4 (GCC 4.7, C), its test, musl built with gcc4 and gnutar-latest built; gcc4-cxx failed in libstdc++ ("No rule to make target .../debug/safe_unordered_container.tcc"), because GNU tar 1.12 ignores the ustar prefix field; x86 job passed |
| 47861464978 | e72c776 | same tree as 47861399038 with a longer deadline: same failure |
| 47863847638 | a7fd163 | from the cache of 47861399038: gcc4-cxx and its hello-world test, gcc10, gcc-latest (GCC 16.2.0 with libgcc and libstdc++) and its wrapper built with no failure; stopped by the deadline while building bash-static, binutils-static, gnugrep-static and linux-headers; x86 job passed |
| 47863939622 | 78fcd3f | same tree as 47863847638 with the full five hours, from the cache of 47861399038: everything built, including linux-headers, the static tools, glibc 2.44 and gcc-glibc (GCC 16.2.0 on glibc) with its wrapper; x86 job passed |
| 47870158585 | 0a5baee | fork 2490144f (the stdenv hookup), from the cache of 47863847638: glibc, gcc-glibc and its test, `minimal-bootstrap.test`, the aarch64-linux `stdenv` (glibc), `hello`, `jq`, `ninja`, `python3Minimal`, `pkgsMusl.stdenv` and `pkgsMusl.hello` all built natively, 1405 new paths in 4 h 23 min; x86 job passed with `hello` and `pkgsMusl.stdenv` also compared |
| 47919924678 | 922ef30 | same tree, from the cache of 47870158585: nothing to build; `hello` and `pkgsMusl.hello` print "Hello, world!" (aarch64 PIE executables on glibc and musl), `jq`, `ninja` and `python3Minimal` (3.14.10, "GCC 16.2.0") run, and the closures of `hello` and `stdenv` hold no path of the bootstrap chain; x86 job passed |

Runs up to 47842989426 build commits of the WIP history of the fork
branch, kept as the branch `minimal-bootstrap-aarch64-wip` (its head
113ea038 for runs 47826738482 and 47842989426).  Later runs build the
clean series on the branch `minimal-bootstrap-aarch64` on master ec17a778:
3d03c7f9 for 47861399038 and 47861464978, 0587fb14 for 47863847638
and 47863939622, and 2490144f, which adds the stdenv hookup, for
47870158585 and 47919924678.  They start from the cache of an earlier run, so they
build only what changed.  The clean series and the WIP head give the
same aarch64 derivations, apart from the two tar fixes of gcc4 and
gcc4-cxx.

## Results

- The chain builds natively on aarch64-linux from the hex0 seed through
  stage0-posix, Mes 0.27.1 with the AArch64 port of MesCC, the TinyCC
  stages, the TinyCC-built tools (bash, coreutils, binutils, make, sed,
  gawk, tar, xz and others), musl, GCC 4.7 (C) and musl built with it.
  Then gcc4-cxx (GCC 4.7, C++), gcc10, gcc-latest (GCC 16.2.0), glibc
  2.44 and gcc-glibc built with no failure, and so did
  `minimal-bootstrap.test` (run 47863939622 and 47870158585).
- With aarch64-linux in `minbootSupportedSystems` of
  `pkgs/stdenv/linux/stage0.nix`, the aarch64-linux `stdenv` bootstraps
  from the hex0 seed with no bootstrap-files, for glibc and for musl
  (`pkgsMusl`), and `hello`, `jq`, `ninja` and `python3Minimal` build on
  it (run 47870158585).  The fork branch drops the aarch64 bootstrap-files
  as the x86 hookup did.
- The x86 job passed in every run that got that far: the x86_64-linux and
  i686-linux `stdenv`, `minimal-bootstrap.test`, `hello` and
  `pkgsMusl.stdenv` derivations of the branch are those of master, so the
  i686 glibc breakage of the earlier draft does not arise.
- "Blocked on MesCC support" meant that no release of Mes has the AArch64
  backend of MesCC.  It lives on the branch wip-aarch64, behind
  unfinished commits, and the tarballs that the earlier draft fetched
  from a personal fork are gone.  The branch uses Mes 0.27.1 with the port
  files of wip-aarch64, links with the word mode of hex2, and fixes a
  register leak of MesCC in switch statements, which made the early
  returns in the AArch64 TinyCC unnecessary.

## Root-cause fixes

- hex2 links AArch64 output of MesCC in word mode (`patches/mescc-tools`)
- MesCC releases the register of a switch expression after the switch
  (`patches/mes/0001`)
- Mes C library: stat and lstat pass the right newfstatat flags without
  SYS_stat (`patches/mes/0002`)
- Mes C library: wchar_t follows the compiler (`patches/mes/0003`)
- TinyCC arm64 assembler pads code with NOPs, not zeros
  (`patches/tinycc/0001`), which replaces removing .p2align from musl
- TinyCC searches libc again after libtcc1 in static links
  (`patches/tinycc/0002`), which replaces the strtod and strtold overrides
- TinyCC wchar_t is unsigned int on aarch64-linux (`patches/tinycc/0003`)
- GMP 4.3.2 and MPFR 2.4.2 get the config.guess and config.sub of GCC 4.7
- gcc4 extracts gengtype-lex.c without --strip-components, which tar 1.12
  lacks
- gcc4-cxx extracts with GNU tar 1.35, since tar 1.12 ignores the ustar
  prefix field of the git archive of GCC
- linux-headers takes ARCH from the host platform, and gcc-glibc the
  name of the AArch64 dynamic linker

## Left to do

- The patches in `patches/` are drafts, not sent upstream.
- The fork branch and the riscv64 branch `minimal-bootstrap-riscv64` both
  change the `ARCH` of linux-headers and the dynamic linker glob of
  gcc-glibc, in different ways; one of them should take the other's
  version when they meet.  This branch keeps `ARCH=x86` for x86, so the
  x86 derivations stay those of master.
- `maintainers/scripts/bootstrap-files/README.md` still names
  `aarch64-unknown-linux-musl.nix` (and `i686-unknown-linux-gnu.nix`,
  dropped by the x86 hookup) as examples of bootstrap-files.
