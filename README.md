<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cinq row heights on Darwin: number cells wrap there

Runners: macos-latest (aarch64, native and Nix), ubuntu-latest (Nix),
windows-latest (native).

- 46369109853: first try (per-character advances), Darwin red.
- 46375559540: diagnostic; ASCII advances are all 9.6328 on Darwin, but a
  number with Chinese text wraps in its radio cell, which wraps by word.
- 46377711706: every column counted, wrapped by glyph, Darwin red.
- 46379211297: Number column measured with word wrapping.  Nix on
  aarch64-darwin, Nix on x86_64-linux, and Windows green.  Native Darwin
  red: cosmic-text overflows in a debug build drawing Chinese text.
