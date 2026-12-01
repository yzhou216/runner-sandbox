<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# zune-jpeg IDCT panic on 0.5.15, 0.5.16-rc3, and git main

Run 46594659464 on ubuntu-latest (AVX2), debug and release.  0.5.15 panics
in both (avx2.rs:156:9 unwrap on None; without default features scalar.rs:37:19
range end 8 for length 0).  0.5.16-rc3 and main (rc4, a0edd15) decode 384 bytes
in both, with and without default features.
