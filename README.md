<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1189 review (f): head variants of lwv43, lwv71, and Semiramide_riconosciuta

Variants of the head da32ec27d of MutopiaProject/MutopiaProject#1189
(`treewide/guile`), engraved with the build of the head and LilyPond
2.26.0, A4 and letter, in the C locale, by
`.github/workflows/mutopia-review-1189b-f-var.yml` (a copy of the
variant workflow of branch `mutopia/2026-12-24-review-1189b`, with the
patch path fixed).  Each variant is a patch under
`mutopia-review-1189b-f/variants/`; the parents are the head states
`lwv43-6`, `lwv71-4`, and `dericonosciuta-2` of run 51565479945.

Runs:

- 51570884550: lwv43 paper settings (staff size, system and title
  spacing, ragged, page-top-space), page breaks, cast-list vspaces,
  vspace definition, custos, missing ALdanceurs include;
  Semiramide_riconosciuta staff size, page-breaking, no-page-break,
  vspace definition.  `l43-version` has a broken patch (a vertical tab);
  `l43-version2` of the next run replaces it.
- 51575393714: lwv43 `ragged-bottom` and `ragged-last-bottom` apart,
  each title spacing apart, cast list with the book title vspaces,
  `\version`; lwv71 paper settings, minimum-Y-extent, custos, markup
  definitions (`w71-novspacedef` fails: `\empty` is used).
- 51581329950: lwv71 vspace definition alone, and with `empty` replaced
  by `\null`.

Outcome:

- lwv43: `ragged-bottom = ##t` causes the 9 compressed pages per paper
  besides page 1 (`l43-noraggedbottom`); `ragged-last-bottom = ##t` and
  `page-top-space` have no effect (render-identical).  The cast-list
  vspaces cause the ink past the bottom of page 1; with the book title
  vspaces removed too, page 1 fits (`l43-castfit`).  The vspace markup
  definition causes the Guile duplicate-binding warning; the missing
  `\version` of lwv43.ly causes "no \version statement found".
  `\custosNote` causes the custos contacts.
- lwv71: no paper setting causes the pages with small staff gaps.  The
  vspace and empty markup definitions cause the Guile warnings;
  `\custosNote` causes the custos and flag contacts.
- Semiramide_riconosciuta: staff size, page-breaking (render-identical,
  no effect), and the no-page-break of the headings do not cause the
  pages with small staff gaps.  The vspace markup definition causes the
  Guile warnings.
