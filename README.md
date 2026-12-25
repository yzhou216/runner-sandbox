# MutopiaProject PR 1188 review (d): engraving of each commit of the Sceaux editions with LilyPond 2.26.0

Session of 2026-12-25 reviewing PR 1188 (DavidEtJonathas, HippolyteEtAricie)
commit by commit, at head 9def3327937e32e3f4bc7c4734a98ccc1f6efae3 on base
5bc90eb8614b3531ef10dc8856874d771ff3547d.

## Runs

| Run | Purpose | Result |
|---|---|---|
| 51794060944 | Smoke test of the colored engraving and the scanner (`test/test.ly`) | Cyclic dependency of StaffSymbol.X-extent from the stencil callback; fixed in 51f6025 |
| 51794897189 | Smoke test after 51f6025 | No cyclic dependency; outlined PDF without glyphs at `-r72000` |
| 51795722815 | Ghostscript variants for the outlines | `-dNoOutputFonts -r7200` keeps every glyph |
| 51795945566 | Every state of the series (`matrix.json`, 48 jobs), A4 and letter | All engraved; the pack step of each job exits 1 under pipefail after the uploads, which is harmless |

## States

Nothing engraves before the add-file commit of each piece, so each state is
the tree of one commit with the update of its piece, the upcase commit, and
the add-file commit merged in (`states/*.patch`, three-way merges of
convert-ly output).  D0x to D2x and H0x to H4x also drop the
max-stretch overrides, without which LilyPond 2.26 stops; D3 and H5 keep
them to show the error.  Ma, Mb, and Mc restore the minimal page breaker of
Hippolyte at 021e85d1ad, 2dd4601277, and 78460a89e5.

## Method

`run.sh` engraves each state as the build does (plain PDF, MIDI, logs) and
again with `rv-color.ily`, which gives every grob a unique color and writes
a table of grobs.  Ghostscript outlines the PostScript output
(`-dNoOutputFonts -r7200`), and `scan.py` turns each color into shapely
polygons, curves flattened to 0.002 pt.  A contact is a distance of 0;
distances under 0.01 pt are listed separately as near misses.

`analysis/compare.py A B` compares two state reports: identical files,
warnings, MIDI notes, compressed pages, differing pages and note head
movement, and contacts gone and new, matched by grob names, origins, and
the nearest note head.  A page is compressed when two vertically
consecutive staves, of one system or of adjacent systems, have facing outer
staff lines less than 5 staff spaces apart (tolerance 0.02).  Ties and
slurs crossing bar lines and span bars, brackets, and span bar pieces are
left out as normal.  `analysis/anygap.py`, `analysis/headkinds.py`,
`analysis/hmove.py`, and `analysis/pdftext.py` are helpers for the
compressed pages, the contact kinds at head, head movement, and the text
of the plain PDFs.
