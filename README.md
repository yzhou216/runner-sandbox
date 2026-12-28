<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1191 (LullyJB/sceaux-2.26): engravings, variants, published MIDI, and strict CI check of the rebuilt commit series with LilyPond 2.26.0

Fix of <https://github.com/MutopiaProject/MutopiaProject/pull/1191>.  The
rebuilt series is in `mutopia-fix-1191/fix.bundle`, on top of
treewide/auto-beam b12cc798c (before run H, 2481ba23e; before run C,
8f4fa9363; at first f88e9d534; all with the same piece directories).
`jobs.json` names each job (the head, its
pieces, files it drops, patches of `patches/` applied to the head, the
locale, and the published MIDI archive to compare with); `engrave.sh`
engraves a job with the build of the tree on A4 and letter, runs a colored
second pass whose contacts `scan.py` measures and `classify.py` sorts, and
compares the MIDI notes with the published files.  The tools come from
mutopia/2026-12-24-review-1191.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51591595308>:
  engrave fix-1191-c bbd8fe596 on f88e9d534 (h05, h08, h22, h56s, h56a,
  h56b, h56c) and its variants.  All succeed.  The MIDI notes match the
  published files: 14/14, 52/52, 37/37, 91/91.  The check job passes
  make --keep-going check with LC_ALL=C.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51594946871>:
  rescan the colored PDFs of the first run.  `scan.py` now picks the font
  subset of each text span by glyph name or advance width.  Before, it took
  the outlines from one subset of a font with two on a page, which gave
  false lyric and title contacts.  Collisions at the head: LWV05 0, LWV08
  0, LWV22 90, LWV56 score 1101, LWV56 parts 1153.  With the staffStart
  placement: LWV22 1852, LWV56 6413.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51639166069>:
  check fix-1191-d 0025595d8, the series rebased onto 8f4fa9363, merged
  into strict-ci 4c9734611 with the 4 piece directories of the head:
  make --keep-going check 0.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51681854711>
  (run A, jobs a-*): round 2 tests on r2-h1 cdbbb19d9 on 8f4fa9363.
  `classify.py` now counts a bracket, brace, or square on staff lines as
  a collision; before, it classed the incipit staves touching the system
  bracket as normal.  Incipit alignment and padding back: 144 bracket
  contacts per paper in LWV22, 318 in the LWV56 score.  Each LWV22 blank
  markup line back: 2 insane-spring errors per paper.  v56-ab00 to
  v56-ab29 remove each of the 30 other autoBeaming settings of LWV56
  alone: only 10, 11, 13, 16, 17, 22, and 29 clear contacts.  v22-aurore
  and v22-nominimal lower nothing.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51684355607>
  (run B, jobs b-*): engrave r2-h2 1da550f65 on 8f4fa9363 and its
  variants; check job passes make --keep-going check with LC_ALL=C.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51720818466>
  (run C, jobs c-*): LWV22 and the LWV56 score at 3aa89ec23 on
  2481ba23e, which keeps the code of \staffStart that lowers the short
  instrument names.  LWV22: only the last page differs from run B (the
  date of the build); the LWV56 score: only the pages of
  EAKnymphesPsyche, with the same collisions.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51721947035>
  (run D, jobs d-*): engrave 3aa89ec23 on 2481ba23e and all variants of
  run B, with v22-noshort and v56-noshort-s.  All succeed.  MIDI notes
  match: 14/14, 52/52, 37/37, 91/91.  Collisions at the head: LWV05 0,
  LWV08 0, LWV22 87, LWV56 score 469, LWV56 parts 926; no slur or tie on
  a ledger line.  The check job merges 3aa89ec23 into strict-ci
  4c9734611 with the 4 piece directories of the head: make
  --keep-going check 0.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51725354376>
  (run E, job e-v56-nobreakbda-p): the basse continue part at 3aa89ec23
  without the 13 \noBreak of BDApsycheRoi/score-basse-continue.ily.
  No system runs past the right margin, where the head has two in A4
  (13.2 and 8.6 points on pages 30 and 31).  Same page counts, no
  compressed page.  Collisions: A4 211 in place of 206 through
  respacing, letter 212 as at the head.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51728415856>
  (run F, jobs f-*): engrave r2-h5 8d843b522 on 2481ba23e, without
  ragged-bottom in LWV05 and LWV08, with the blank LWV22 markup lines
  removed in two commits and the 13 \noBreak of BDApsycheRoi removed in
  one, and its variants.  All 50 jobs succeed; the check job passes.
  v0508-rb (ragged-bottom back) gives PDFs and a preview byte-identical
  to the run D heads; without it, LWV08 has 40 A4 and 41 letter pages
  in place of 41 and 42.  `overrun.py` lists the staves that end past
  the most common right end of a PDF: with the 13 \noBreak back, three
  systems of the A4 basse-continue part run past it, bars 25 to 28 by
  13.25 points and 32 to 34 by 9.38 on page 30, 41 to 44 by 8.67 on
  page 31.  Run E's "two, 13.2 and 8.6 points" merged two systems.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51757463995>
  (run F2): the basse-continue part in the states of the \noBreak along
  the series.  Every job fails: the unpinned nixpkgs of the measurements
  moved to a revision whose mupdf does not build.  engrave.sh and
  rescan.sh now pin it to the project's 9166c1c57.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51758612346>
  (run F2 again, after the pin): with the 13 \noBreak and the autoBeaming
  settings back, as before the removal of the \noBreak, the A4 part has
  101 pages and two systems past the margin, bars 32 to 34 by 3.85
  points and 41 to 44 by 2.73; without the \noBreak after bar 32, only
  the second; without those after bars 32 and 41, none.  With the
  max-stretch overrides back as well, the build fails ("Unbound
  variable: ly:align-interface::calc-max-stretch").  Without the
  \noBreak after bars 25, 32, and 41 and without the autoBeaming
  settings, as at the head: no system past the margin, 103 A4 and 104
  letter pages.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51759702654>
  (run G, jobs g-*): engrave r2-h6 11804ac6c on 2481ba23e, which removes
  the \noBreak after bars 32 and 41 before the autoBeaming removal and
  the one after bar 25 after it, and its variants.  All 51 jobs succeed.
  MIDI notes match: 14/14, 52/52, 37/37, 91/91.  Collisions at the head:
  LWV05 0, LWV08 0, LWV22 87, LWV56 score 469, LWV56 parts 931; no
  system past the right margin in any PDF.  color.scm now writes the
  offset of each staff after page breaking (`evidence/sys`), through the
  page-post-process paper variable that a wrapper of ly:book-process
  sets; staffgaps.py of this run reports no compressed page, because
  staff-staff-spacing reads as unset there, and now takes the default
  basic distance, 9 staff spaces.  With it, pages with two staves of one
  system closer than 9 staff spaces: LWV05 A4 1 and letter 1, LWV08 16
  and 18 (14 and 15 with ragged-bottom, the pages that LilyPond warns
  about), LWV22 9 and 10, LWV56 score 7 and 6, parts none.  The check
  job merges 11804ac6c into strict-ci 4c9734611: make --keep-going check
  0.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51764459041>
  (run H, check only): the series rebuilt onto treewide/auto-beam
  b12cc798c, r2-h7 6550f0e4b, whose ftp/LullyJB is that of r2-h6.  The
  check job merges it into strict-ci 4c9734611: make --keep-going check
  0.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51793995167>
  (run I) and
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51794499060>
  (run J, which lists text of no grob span by span): `inkpast.py` on the
  colored PDFs of the run G heads lists the ink that ends more than half
  a point past the most common right end of the staves of each PDF
  (`results/inkpast-run-g.txt`).  Lyric hyphens at the end of a system,
  0.5 to 3.0 points past: LWV08 2 in A4 and 3 in letter, LWV22 4 and 4,
  LWV56 score 44 and 35, basse-continue part 46 and 37, voix part 63 and
  63.  Text of no grob: the justified paragraphs of the text pages of
  LWV05 and LWV08, up to 1.9 points; the LWV22 title, 6.79 points in
  A4; the heading of the first choir of the LWV56 prologue, 2.99 and
  14.48 points in the score, and one heading of the prologue in each
  part, 15.36 points in A4 and 16.36 in letter.  No other grob.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51797455216>
  (run K, jobs k-* and l-*): at r2-h8 83e7c36e3, the incipit overrides
  of LWV22 and LWV56 put back in each subset, the four argument spaces
  of LWV08 put back three at a time, the max-stretch overrides of LWV56
  put back in layout.ily and in part.ly apart, and the font settings of
  the LWV22 title and the LWV56 headings and of the LWV05 and LWV08
  entree texts each removed alone.  The right alignment and the padding
  of the incipit each clear the 288 contacts of incipit staff lines with
  the bracket.  Without `\abs-fontsize #12`, the LWV22 title ends within
  the staves.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51800158731>
  (run L, jobs m-* and n-*): at r2-h8, the heads with the gaps between
  systems measured as well, a page being compressed where two staves of
  one system are less than 5 staff spaces apart edge to edge or two
  systems less than 8, 0.02 staff spaces of tolerance; each of the 153
  break commands and staff sizes removed alone; each autoBeaming setting
  removed alone; each setting of the LWV56 headings and of the entree
  text of LWV05 and LWV08 removed alone.  288 of 291 jobs succeed, 3 are
  skipped.  Compressed pages at the head, A4 and letter: LWV05 7 and 6,
  LWV08 28 and 21, LWV22 23 and 18, LWV56 score 28 and 32.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51834741364>
  (run M, jobs o-*): r3-h2 b8b19aa8c, r2-h8 with the autoBeaming
  settings and the `\noBreak` after bar 25 of BDApsycheRoi back, the
  incipit padding back, and the LWV22 title without `\abs-fontsize #12`:
  the heads, the break screen again for the outputs with sung staves,
  chains of break removals, the spacing settings each removed alone, the
  Partie text of LWV05, the incipit Y-offset, the commands renamed for
  the warnings, and the old auto-beam setting of LWV05 put back.  199
  jobs succeed.  Compressed pages at r3-h2, A4 and letter: LWV22 23 and
  19, LWV56 score 30 and 32, basse-continue part 7 and 4.  The renamed
  commands of LWV05, LWV08, and LWV22 leave every PDF and MIDI file
  byte-identical and end the "imported from both" warnings; the LWV56
  parts fail with the options registered, since `ly:add-option` with a
  default of `#f` rejects the string that the part files set for `part`.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51867094637>
  (run N, jobs q-*): r3-h2, each remaining setting of the `\paper` and
  `\layout` blocks (paper size, margins, line width, ragged settings,
  indents, `minimum-Y-extent`, `incipit-width`), the staff sizes, and the
  `\break` commands of LWV05 and LWV08 removed alone, each after the
  removals before it in commit order; the chain of the basse-continue
  removals; the incipit settings at r3-h2; LWV56 with the commands
  renamed and the options registered, `part` with `#:type
  'string-or-false`.  Cancelled after 111 of its 195 jobs: the parts jobs left
  assumed the removal of two `\partPageBreak` commands that stay.  The
  LWV08 indent lowers its letter count from 21 to 20; the LWV56 margins
  and line width removed together lower the score from 29 and 31 to 23
  and 27; the `incipit-width` and `indent` settings of LWV22 and LWV56
  are needed by the incipit code and fail when removed.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51871197299>
  (run P, jobs r-*): r3-h2, the removals after the LWV08 indent, the
  LWV56 score after b55 and b56, and the LWV56 parts after the
  basse-continue chain, each removed alone after the removals before it
  in commit order; the margins of LWV22 and LWV56 together; the heads
  and incipit jobs again with the contact classes and borderline pages
  of the coordinator's 19:45Z, 20:10Z and 20:45Z notes.
  Cancelled after 3 of its 162 jobs, as the shared runners took about
  five minutes a job.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51873404817>
  (run Q, jobs r-*, o-h22, o-h56s, and the incipit jobs): the jobs of
  run P less the `indent = \largeindent` settings of single scenes other
  than the 12 of the score whose first system lies on a compressed page
  after the removals before them (the tests of the parts follow for
  their scenes that start on a compressed page), and less the jobs that
  repeat a state of another job.  All 78 jobs succeed.  After the LWV08
  indent, the system spacing lowers LWV08 from 28 and 20 compressed
  pages to 23 and 18.  The LWV22 margins and line width together raise
  it.  In the LWV56 score after b55, b56, and b97, only the system
  spacing lowers the count; the margins and line width together then
  lower A4 from 13 to 10 and raise letter from 9 to 15.  In the LWV56
  parts after the system spacing, the system padding, the staff size 18,
  the `ragged-last` of the silence template, and the margins and line
  width together each lower some part files.  The evidence came through
  the orphan branch mutopia/2026-12-28-fix-1191-collect (run
  <https://github.com/yzhou216/runner-sandbox/actions/runs/52317362961>),
  as `gh` on the local machine was locked.
- run R (jobs s5-*): r3-h2, the LWV56 parts settings after the system
  spacing removed one at a time in commit order, each on the parent the
  removals before it leave; the same shared settings in the score; the
  LWV56 incipit padding after the removal of the other three incipit
  overrides.
