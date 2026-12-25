# MutopiaProject PR 1183 review m: commit by commit, 1b772e632..0656b2553

Each of the 33 commits of treewide/entries and its parent are engraved
with build-aux/engrave-piece.sh of the commit (convert-ly to 2.26.0
included), A4 and letter, then again with rv-color.ily for vector contact
measurement (review-1183m/scan.py, glyph outlines from Ghostscript
-dNoOutputFonts, flattened to 1e-5 pt for every pair within 0.03 pt).

Runs:

- 51814645265: first matrix, cancelled before it finished.
- 51814843539: all states (K0-K11 k130, H0-H5 hallelujah, O-* op76-n1
  to n6 with the variants of review-1183m/variants, V0-V3 vivaldi-o3).

Borderline contacts (area under about 1e-3 or distance under 0.01 pt)
were checked again off the sandbox with font outlines from the plain
PDFs (fontTools and PyMuPDF), since the Ghostscript outlines are not
accurate below about 0.005 pt.
