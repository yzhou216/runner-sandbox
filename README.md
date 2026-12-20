<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: independent review of treewide/pitch (MutopiaProject#1185) at a402f8250, engraved with LilyPond 2.26.0 and the tooling of #1176 at 41b7e30a6, with an event dump of k581 and variants of its offsets

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
at a402f8250 (53 commits on 37e804ce2), with the tooling of
<https://github.com/MutopiaProject/MutopiaProject/pull/1176> at
41b7e30a6.  All jobs run on `ubuntu-latest`.

## Files

- `mutopia-review-1185e/ftp.diff`: the tree of a402f8250 under ftp/,
  applied to the tree of 41b7e30a6.
- `mutopia-review-1185e/nocorr.diff`: 78ab705a2, 651fa1d70, 9f6d3d8fd,
  cf5af1eff, and 2290cd17f reverted onto a402f8250 (copy k581-nocorr).
- `.github/workflows/mutopia-review-1185e.yml`: jobs engrave, k581var,
  sceaux, sceaux-parts, and ragged, compared with run 50511144955.
- `.github/workflows/mutopia-review-1185e-events.yml` and `events.ly`:
  the dynamics, hairpins, text scripts, and marks of each part of k581
  and k581-nocorr, after convert-ly 2.26.0; copy k581-nomarkiv
  (`k581-markings.py`) without the `extra-offset` of the marks of the
  fourth movement.
- `.github/workflows/mutopia-review-1185e-turns.yml`: copy
  k581-noturn (`k581-turns.py`) without the `\raiseScript` of the turns
  of bars 25 and 75 of the second movement in violin1-ii.ly.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/50540700758>:
  engrave, k581var, sceaux-parts, and ragged pass; sceaux fails only at
  its comparison with the published MIDI (Messiah and PremierLivre, as
  the pull request describes).  Against run 50511144955 (tooling
  df3e94724): the same MIDI notes and velocities, the same staff
  positions in all 84 PDFs of the pieces, the 3 Sceaux scores, and the
  24 part scores, the 140 Sceaux MIDI files byte for byte, the same k581
  contacts, and the same warnings but one "Fontconfig error" fewer each
  in BWV549prelude, Lobt, and ChristlagMut.  The `\lowerText` of
  "f senza sordino" of violin 2 moves the words 3.4 pt down and changes
  no contact; the words cross the bar line with and without it.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/50568017613>:
  the event dump matches each correction of the pull request; the head
  parts have no warning, k581-nocorr has 25 "Ignoring non-music
  expression".  Without the `extra-offset` of markingsIV, 15 contacts
  of "Var. I" to "Var. IV" with slurs, clefs, an f, and the page number
  go away, in the A4 score (page 20), the A4 and letter violin 2 parts
  (page 4), the letter clarinet part (page 6), and the letter cello
  part (page 4); the staff positions of all 12 PDFs are the same.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/50569888028>:
  without the two `\raiseScript`, the 8 contacts of the turns with
  slurs go away (A4 score pages 10 and 13, letter score pages 11 and
  14, page 3 of both violin 1 parts); the staff positions are the same.
- Run 50569887937 (events again) was cancelled.
