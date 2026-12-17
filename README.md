<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: VivaldiA/O8/winter with and without ragged-bottom (2af1c3486, MutopiaProject#1192), engraved with LilyPond 2.26.0, and the gaps between its staves

Commit 2af1c3486 of master removed `\paper { ragged-bottom = ##t }` from
`winter-score.ly`.  This session engraves the piece as master f0ea24846
has it, without `ragged-bottom`, beside a copy with it restored
(`winter-rb`), and measures the staff gaps of every PDF, as the job
ragged of `mutopia/2026-12-16-review-1185` did for spring and summer.

## Files

- `mutopia-winter-ragged/winter.diff`: `git diff --binary a4f174ed9
  f0ea24846 -- ftp/VivaldiA/O8/winter`, applied to the tooling of
  `collection-pages` at a4f174ed9 (#1176); the job checks that the tree
  of the piece is then a87096ef3, that of master.
- `mutopia-winter-ragged/ragged-bottom.diff`: the diff of 2af1c3486,
  applied in reverse to the copy; the job checks that its
  `winter-score.ly` is then blob 85e850283, that of 2af1c3486^.
- `mutopia-winter-ragged/lilypond`: wrapper that writes the paper size and
  file of each run of lilypond to the log of the piece.
- `mutopia-winter-ragged/gaps.py`: `gaps` groups the staves of each page
  into systems by their SystemStartBar and lists the gaps within and
  between systems, with the natural gaps from the measured staff space;
  `compare` lists the pages whose staves are at different positions in
  two PDFs.  Run locally on the PDFs of run 49925482348, it gives the
  compressed pages that session found for spring and summer.
- `mutopia-winter-ragged/midi-notes.py`: from `mutopia/2026-12-14-pitch`.
- `mutopia-winter-ragged/defaults.ly`: prints the spacing defaults of
  LilyPond that the natural gaps assume.
- `.github/workflows/mutopia-winter-ragged.yml`: one job, engrave.

## Runners

ubuntu-latest, with Nix and LilyPond 2.26.0 from the flake of the tooling.

## Runs

- 49971766729 (098cdd1): both pieces engrave with `make check-pieces`,
  which passes.  <https://github.com/yzhou216/runner-sandbox/actions/runs/49971766729>

  Spacing defaults: staff-staff 9 (minimum 8), system-system 12
  (minimum 8), score-system 14, `ragged-last-bottom` #t.  At staff size
  18 (score) the natural gap is 22.4 bp within a system and 35.9 bp
  between systems; at 20 (parts) 24.9 and 39.8 bp.

  Warnings: the score with `ragged-bottom` warns "ragged-bottom was
  specified, but page must be compressed" and "page N has been
  compressed" for A4 pages 2, 4, 5, and 18 and letter page 1.  Without
  it, no run warns.  The parts warn in neither build.  The first run of
  the job also printed "Fontconfig error: No writable cache directories".

  MIDI: the 3 MIDI files are the same byte for byte (851, 2699, and 3255
  notes).

  Compressed pages of the score, the same in both builds, with the same
  staff positions:

  | Score | Pages | Within systems (natural 22.4) | Between systems (natural 35.9) |
  |---|---|---|---|
  | A4, 21 pages | 2 | 18.9 (15 of 16 gaps) | 21.7 to 25.1 |
  | | 4 | 19.8 to 21.2 (16 of 16) | 25.6 to 28.6 |
  | | 5 | 19.3 (15 of 16) | 23.5 |
  | | 18 | 19.4 to 22.0 (16 of 16) | 23.8 to 32.8 |
  | letter, 22 pages | 1 | 22.39 against 22.42 at force 0 | 36.9 (pushed apart by content) |

  The 4 compressed A4 pages are the only ones with 4 systems; every other
  page holds 3.  Both builds have the same page count and systems per
  page.  The other pages differ: with `ragged-bottom` they keep natural
  gaps, and without it LilyPond stretches them, to 24.6 to 27.9 bp within
  systems and 50.5 to 101.9 between systems on 17 A4 pages, and 22.8 to
  26.2 and 38.5 to 91.4 on 21 letter pages.

  So removing `ragged-bottom` compressed no page more and fixed none: it
  hid the warnings of the 5 compressed pages and stretched the rest.

  Parts: the same staff positions on every page in both builds.  Their
  gaps between systems fall below 39.8 bp, without a warning since the
  parts never set `ragged-bottom`, on A4 cello 1 to 3 (smallest 37.9),
  solo 1, 2, 4 to 6 (35.7), viola 1 to 3 (39.3), violin1 1 to 4 (37.3),
  and violin2 1 and 2 (34.8), and on letter cello 1 to 3 (38.2), solo 1,
  3 to 6 (36.2), violin1 1 to 4 (34.6), and violin2 2 to 4 (38.2).
