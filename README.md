<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review 1183o of MutopiaProject pull request 1183 at 2652f3f90, commit by commit

Fresh review of MutopiaProject/MutopiaProject#1183 (treewide/entries), 32
commits 1b772e632..2652f3f90, under the rules of 2026-12-25.  Each piece
is engraved at the base and at each commit that changes it, A4 and
letter, with the build of that commit and LilyPond 2.26.0, point-and-click
on; `r1183o/measure.py` measures the PDFs and MIDI files and
`r1183o/compare.py` compares each state with its parent.  `geom.py` comes
from mutopia/2026-12-25-review-1182f, with side-by-side note heads
counted and a fine rebuild of the outlines for near misses.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51833365996>
  (`mutopia-review-1183o.yml`): every state of the series, at the base
  and at each commit that changes a piece, A4 and letter, with the build
  of that commit; contacts, near misses, gaps, systems, MIDI notes, and
  warnings, compared with the parent state; `nix fmt` at each commit.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51839629071>
  (`mutopia-review-1183o-2.yml`): the PDFs of run 51833365996 measured
  again with flags on the note heads of their own stems and hairpins and
  dashed lines on bar lines written to `natural.tsv`; 13 head variants
  without the kept breaks and staff sizes of k130, op76-n1, and op76-n3;
  and the pairs of `r1183o/fine.txt` measured by two methods with
  `r1183o/fine.py`.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51840696530>
  (`mutopia-review-1183o-3.yml`): 12 head variants without the
  `BarNumber` padding and font size of k130, op76-n1, op76-n3, and
  op76-n6, alone and together with the breaks and staff sizes of the same
  files.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51843027697>
  (`mutopia-review-1183o-4.yml`): the heads measured again with fingering
  digits and trill or arpeggio glyphs on staff lines written to
  `natural.tsv`; head variants without one `BarNumber` setting each (the
  padding of one movement of k130, the font size of op76-n1 and
  op76-n3), and op76-n3 without its padding and one break or its staff
  size.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51843444332>
  (`mutopia-review-1183o-5.yml`): op76-n3 without the third
  `\bar "||" \break` of movement II and without one more break or
  setting each.

## Results

At the head, the third `\bar "||" \break` of movement II of op76-n3
(`ii-violin1.ily:91` and the same break of the other parts) starts page
10 of the letter `score.pdf`; without it the file has 1 compressed page
instead of 2 (n3v-pos3), and no other break lowers the count after it.
Without the `BarNumber` padding, the A4 `violin2.pdf` of op76-n1 has 0
compressed pages instead of 2, the letter `score.pdf` of op76-n3 1
instead of 2 (0 together with that break), and some k130 parts fewer
(padding of movement II of horn 3, movement IV of the basso).  The tie
of `i-viola.ily:18` of op76-n4 reaches 0.00068 pt into its whole note on
page 1 of the letter `score.pdf` (fine.py, both methods); it is 0.00577
pt from it in A4.  No fingering, trill, or arpeggio glyph touches a
staff line at the heads.
