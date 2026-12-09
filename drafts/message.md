<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

aarch64-linux now bootstraps natively from hex0: stdenv, hello, jq, ninja and python3Minimal build on it (sandbox runs 47870158585 and 47919924678).  riscv64-linux builds natively through glibc and gcc-glibc on RISE; the stdenv is still in progress.

Branches: github.com/yzhou216/nixpkgs minimal-bootstrap-aarch64 and minimal-bootstrap-riscv64.

The aarch64 branch leans on your work: the Mes aarch64 port and bugfixes, the tinycc-bootstrappable and TinyCC branches, and the gcc 4.7 aarch64 backport.  The riscv64 branch follows your linux-headers and dynamic linker changes.

How would you like to split this?  I can rebase onto #494106 and keep only the native stdenv hookup, or send the Mes/TinyCC/GCC pieces separately for you to fold into #487398.  Happy to credit you in the commits either way.
