<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject#1220 at db7caf74b, engraved with LilyPond 2.26.0

Second review of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
(branch `remaining-failures`), commit by commit, on `origin/catalog-keys`
5fa3f06f7 up to db7caf74b.  Every job ran on `ubuntu-latest` with the
project's own `nix develop` shell (LilyPond 2.26.0).  The workflow is
`.github/workflows/mutopia-review-1220b.yml`; the scripts and patches are
in `mutopia-review-1220b/`.

## Runs

- 51544467370 (`states.json`): each commit of the PR that changes a piece
  and its parent, A4 and letter, with `make pieces` and the catalog checks;
  the variants that the messages of rialto_ripples and autumn cite, with
  the update applied (rialto-p, au-p, au-c0, au-c1); KV594 and REMIX_AE_I
  at #1178, #1180, #1182, and #1185; reproduction of both update commits
  with convert-ly 2.26.0 and `nix fmt`; `nix fmt` at every commit; the
  MIDI files of the heads against those of the old site.  Every job
  passed.
- 51547810749 (`states2.json`): appearance code of autumn and
  rialto_ripples removed from the heads c2e5efae1 and c6142d952: the
  `\break` and `\noBreak` of the sonnet, `set-global-staff-size 18`, the
  `outside-staff-priority` overrides, `keep-inside-line`, `\hspace #-10`,
  the stem and shift code, the `BarNumber` padding, and `interscoreline`
  (that patch dropped the whole `\layout`, so guitars 1 and 2 had no
  PDF; run 51549740939 repeats it).
- 51549740939 (`states3.json`): `\voiceOne` and `\voiceTwo` for the stem
  code of autumn (all, and bars 49 to 58 of movement 3 only) and of
  rialto_ripples (with no stem code on the a of bar 36), the stem code of
  bar 36 of rialto_ripples alone, `set-global-staff-size 18` removed with
  `ragged-bottom` restored, and an empty `\layout` for `interscoreline`.

## Outcome

- The commit claims hold: the U+0095 glyph warnings and the
  check-glyphs, check-typesetters, and check-instruments failures go as
  stated; both updates reproduce except for the listed hand edits; the
  MIDI notes match the old site.
- `set-global-staff-size 18` of the autumn score causes its compressed
  pages (A4 12, 17, 18, and 9 once ragged-bottom goes; letter 1 and 11)
  and three accidental-on-slur contacts of the score.  Removing
  ragged-bottom leaves those pages with the same distances and only
  silences the warnings.  Without the staff size the A4 score is clean
  and letter pages 3, 18, 19, 24, and 25 compress (with ragged-bottom,
  warned) or 3, 6, 17, 18, 23, and 24 (without).
- `\voiceOne`, `\voiceTwo`, and `\oneVoice` for the stem code of
  rialto_ripples, with no stem code on the a of bar 36, remove the tie on
  a note head of bar 32 and the ties on ledger lines of bar 33 in the
  score, with no warning and the same MIDI.
- The stem code of autumn causes no contact; `keep-inside-line` and
  `interscoreline` have no effect; `\hspace #-10` keeps a sonnet line on
  the paper (without it, ink passes the right edge of A4 solo page 3).
- Pages compressed at the heads by LilyPond's default placement (system
  distance below 12 or staff distance below 9 staff spaces): every part
  of autumn and the letter parts of guitars 2 and 3 of rialto_ripples.
