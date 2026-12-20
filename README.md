<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: treewide/pitch (MutopiaProject#1185) at 2b98cb87e, engraved with LilyPond 2.26.0 and the tooling of #1176 at 3b264e4d0, with variants of the k581 offsets that it removes

Engraving of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
at 2b98cb87e (55 commits on 37e804ce2), after the fixes of the fourth
review, with the tooling of
<https://github.com/MutopiaProject/MutopiaProject/pull/1176> at
3b264e4d0, compared with run 50540700758 of
`mutopia/2026-12-19-review-1185e`, which engraved a402f8250 with the
tooling at 41b7e30a6.  All jobs run on `ubuntu-latest`.

## Files

- `mutopia-fix-1185e/ftp.diff`: the tree of 2b98cb87e under ftp/,
  applied to the tree of 3b264e4d0
  (`git diff 3b264e4d0 $(git merge-tree --write-tree 3b264e4d0 2b98cb87e) -- ftp`).
  The commit that adds it names db67abef3, which has the same tree as
  2b98cb87e; only commit messages differ.
- `mutopia-fix-1185e/k581-variants.py`: copies of k581 that put back
  what 2b98cb87e removes: k581-markiv, the `extra-offset` of the marks
  of markingsIV in defs.ly, and k581-raise, the two `\raiseScript`
  before the turns of bars 25 and 75 of the second movement in
  violin1-ii.ly.
- `.github/workflows/mutopia-fix-1185e.yml`: jobs engrave, k581var
  (event dump, variants, contacts, layout, MIDI), sceaux, sceaux-parts,
  and ragged.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/50594933420>:
  engrave, k581var, sceaux-parts, and ragged pass; sceaux fails only at
  its comparison with the published MIDI (Messiah and PremierLivre, as
  the pull request describes).  Against run 50540700758:
  - The same MIDI notes for the 27 pieces and the 140 Sceaux MIDI files
    byte for byte.  The velocities differ only in 4 files of the first
    movement of k581 (the clarinet, violin 1, and cello parts and the
    score), from the cello crescendo ending on b,4 in bar 39, the
    `\cresc` of the cello in bar 57, the clarinet crescendo ending on
    fis''8 in bar 72, and the violin 1 decrescendo of bar 143 ending on
    its tied note in bar 144.
  - The same staff positions in all 84 PDFs of the pieces, the 3 Sceaux
    scores, and the 24 part scores, with the same page counts.
  - The same warnings, but one "Fontconfig error" more each in
    BWV549prelude and bwv599; k581 and the variants have none.
  - The event dump of k581 differs only in the 4 changes above.
  - Contacts of k581: 15 fewer of "Var. I" to "Var. IV" (A4 score
    page 20, both violin 2 parts page 4, letter clarinet part page 6,
    letter cello part page 4) and 8 fewer of the turns with their slurs
    (A4 score pages 10 and 13, letter score pages 11 and 14, both
    violin 1 parts page 3).  k581-markiv and k581-raise have exactly
    these contacts back, the staff positions of k581, and its 24 MIDI
    files byte for byte.  On page 3 of both scores, the scan reports
    other touching chord noteheads that did not move, since the cello
    cresc. changes how the PDF groups glyphs into text spans.
  - The same compressed pages: spring A4 12, 13, 21, 23, summer A4 1,
    13, summer letter 6, 12, 15, and none in k581.
