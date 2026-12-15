<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia sorop1: same music before and after removing \omit TupletNumber

`collections/sorop1/boekje.ly` of MutopiaProject/MutopiaProject at
844f1415d (the `collection-pages` branch of #1176) drops five
`\omit TupletNumber` lines that replaced tuplet number settings which
convert-ly leaves unfinished.  `mutopia-sorop1-tuplets/boekje-old.ly` is
the file at 148d2bd81, before the removal.

Run 49487756742 on ubuntu-latest engraved both with the LilyPond of the
flake, and again with `event-listener.ly`, which wrote the events of all 8
scores to one `.notes` file each.

- Both engrave to a PDF, each with the same 154 warnings.
- The comparison step failed because the point-and-click column of each
  event holds the source line, which moves when lines are removed.  With
  that column removed, the 3294 events, 2970 of them notes, are identical.
