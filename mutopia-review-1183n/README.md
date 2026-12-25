<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
# Review of MutopiaProject pull request 1183 at 0656b2553, head in depth

Fresh review of MutopiaProject/MutopiaProject#1183 (treewide/entries), 33
commits 1b772e632..0656b2553, under the stack 1224 rules of 2026-12-25.
Scripts adapted from mutopia/2026-12-25-review-1182f: `geom.py` now
measures each candidate contact again on outlines flattened within 2e-6
pt, and a gap under 0.01 pt a third time on the exact curves.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51796337289>:
  the 9 pieces at 0656b2553, A4 and letter, with the published MIDI files.
  All 9 jobs succeeded.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51797652991>:
  the PDFs of the first run measured again, with flags on their own note
  heads, the notes of accidentals and flags, and the second measure on
  butt caps.  Succeeded.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51802720124>:
  the PDFs of the first run measured again, with ink under white
  objects, bracket and spanner arms apart from ledger lines, every object
  right of the staves, unrounded staff line positions, and the depth of
  small overlaps; and 12 variants of the head: the manual beams of
  `violin2-i.ly:49-54` of k130, the beams of `flute1-ii.ly:25` of k130,
  `^` and `\italic` together on the "con sordino" and "senza sord." of
  k130 and the "sempre stacc." of op76-n2, `\dynamic` alone and with
  `\italic` on the "poco f" of op76-n1, `_` alone, `\dynamic` alone, and
  all three settings on `iii-viola.ily:69` of op76-n2, `\italic`,
  `\dynamic`, and both on `ii-violoncello.ily:49` of op76-n6, and the "!"
  of `i-viola.ily:205` and `iv-violin1.ily:56` of op76-n6.  All 22 jobs
  succeeded.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51817428356>:
  7 variants of the head that check the variants of the
  description there: `\italic` alone and `^` alone on the texts on bar
  lines of k130 and op76-n2, `\italic` alone on those of op76-n1,
  op76-n4, and op76-n6.  All 8 jobs succeeded.
