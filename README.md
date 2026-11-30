<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# cosmic-text measures Chinese monospace text as infinite on macOS

Debug builds of `repro/` on macos-latest (26.7.2) and ubuntu-latest, with
cosmic-text 0.15.0 and 0.19.0.  Run 46396681406: on macOS the monospace
fallback for Han text picks GB18030Bitmap, whose units per em is 0, so line
and glyph widths are infinite.  `SubpixelBin::new(inf)` panics at
glyph_cache.rs:100.  Ubuntu without a CJK font is finite.  Runs 46395410572,
46395777682, 46396187972, 46396455908 are earlier steps.
