<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
# Review of MutopiaProject pull request 1188 at 9def33279, head in depth

Scripts adapted from mutopia/2026-12-25-review-1183n.  LilyPond 2.26.0;
measuring tools pinned to nixpkgs 9166c1c574e359658c018c4a8a852ded7e553a18.

Runs:

- 51814150188 (mutopia-review-1188e.yml, states.json): D@head, H@head,
  A4 and letter, published files for MIDI comparison.
- 51816637066: re-measure of the head PDFs with the font subset fix.
- 51817937261 (mutopia-review-1188e-m.yml, states-m.json): re-measure
  with geom_m.py.
- 51817500078 (states-m.json variants): D-sss D-pad D-ss D-ssp D-opt
  D-vs D-bv D-tem H-sss H-pad H-ss H-vs H-bv.
- 51818931259 (v2): cancelled, superseded by 51819193164.
- 51819193164 (v2, states-v2.json): H-hb15 H-hb19 H-hb25 H-hb29 H-hc
  D-hb D-rag D-pad0.
- 51819309649 (v3, states-v3.json): R-Dfdb R-Deaa R-Dffc R-Dminb R-Hacf
  R-Hefi, removed breaks or page breaker restored at head.
- 51821149010 (v4, states-v4.json): D-tr.
- 51821755537 (v5, states-v5.json): D-opt2.

Each variant is the head with the patch of the same name in patches/.
