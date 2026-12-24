<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1188 (treewide/sceaux-2.26): head engravings, contacts, compressed pages, and variants with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1188> at
head 6731ebd57 (not restacked; base 5bc90eb86).  Tools come from
`mutopia/2026-12-24-review-1191` (`engrave.sh`, `color.scm`, `scan.py`,
`classify.py`), with two changes: `scan.py` keeps the subset tag in font
names (`pymupdf.TOOLS.set_subset_fontnames(True)`), since pages with two
subsets of one font read glyphs from the wrong subset and gave false lyric
and text contacts; and `gaps2.py`, which tells staff gaps within a system
(joined by a start bar) from gaps between systems.  `staffgaps.py` and the
page hook in `color.scm` did not work (the hook never fired) and are unused.

## Runs

- 51638674255 (fd1c75f): round 1, heads hDs, hDp1, hDp2, hH with the old
  scanner, and `make --keep-going check` on strict-ci merged with the head:
  0.  Contact totals equal those of the PR description.
- 51641632695 (e249835): round 2, heads rescanned with the subset fix
  (David score 435 A4, 425 letter; parts 635, 618; Hippolyte 929, 920),
  and variants vDxo1, vDxo2 (CBDjoadab TextScript extra-offset removed: the
  14 StaffSymbol/TextScript contacts of the parts go, none added), vDpad
  (David InstrumentName padding removed: same contacts), vDnob (David
  breaks removed), vHgr (Hippolyte grace skips removed), vHnob (Hippolyte
  breaks removed).
- 51644000281 (daf59ca): round 3, vDbFFC, vDbCBC, vDbADA (one piece's
  breaks each), vDta (ACA and ADA TextScript alignment: no change),
  vDnobP1, vDnobP2 (parts without breaks), vHbACC (no change), vHg4 (grace
  skips of BAD, DBD, DBA, CCA), vHfs (Clef full-size-change of the
  character marks removed).
