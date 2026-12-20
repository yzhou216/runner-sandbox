<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of treewide/pitch (MutopiaProject#1185) at 2b98cb87e with the tooling of #1176 at e76437c93, with a collision scan of every PDF

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
at 2b98cb87e (55 commits on 37e804ce2), engraved with LilyPond 2.26.0
and the tooling of
<https://github.com/MutopiaProject/MutopiaProject/pull/1176> at its head
e76437c93, compared with run 50594933420 of
`mutopia/2026-12-20-fix-1185e`, which engraved the same tree with the
tooling at 3b264e4d0.  All jobs run on `ubuntu-latest`.

## Files

- `mutopia-review-1185f/ftp.diff`: the tree of 2b98cb87e under ftp/,
  applied to the tree of e76437c93
  (`git diff e76437c93 $(git merge-tree --write-tree e76437c93 2b98cb87e) -- ftp`),
  byte for byte the `ftp.diff` of `mutopia/2026-12-20-fix-1185e`.
- `mutopia-review-1185f/k581-variants.py`: k581-bare, without the
  extra-offset helpers and overrides that k581 keeps, and k581-nodir,
  without its direction commands.
- `mutopia-review-1185f/scan.py`: `collide.py` on a range of pages, with
  the source lines of the point-and-click links that meet each contact.
- `mutopia-review-1185f/gaps.py`: pages compressed below 5 staff spaces
  between staves.
- `mutopia-review-1185f/rotscan.py`: `collide.py` and the staff gaps of
  the landscape pieces, whose music the 2.26 build draws sideways on
  portrait pages, after drawing each page rotated onto a landscape page.
- `mutopia-review-1185f/real.py`: the contacts of the scans without the
  known artifacts, per PDF.
- `mutopia-review-1185f/flag.py`: the contacts whose source line carries
  appearance code.
- `mutopia-review-1185f/acc.py`: the accidental contacts with a slur or
  note whose linked note has a forced accidental.
- `mutopia-review-1185f/midifull.py`: onset, pitch, length, and velocity
  of every note of every track of two sets of MIDI files.
- `mutopia-review-1185f/events.ly`: the event dump of the earlier
  sessions, with articulations and trill spans.

## Runs

Run <https://github.com/yzhou216/runner-sandbox/actions/runs/50652989524>
at d8d7da1: pnc-pieces, pnc-sceaux, engrave, sceaux-parts, k581var,
ragged, and the 16 scan jobs succeed; sceaux fails only at its
comparison with the published MIDI, as in runs 50594933420 and
50540700758.

- Against run 50594933420 (tooling at 3b264e4d0): the same staff
  positions on every page of the 84 PDFs and of the Sceaux scores, the
  same warnings but for one Fontconfig line, the same contacts in the 12
  k581 PDFs, and byte-identical MIDI files.
- Against run 50540700758: only the 4 velocity changes listed in the
  description of #1185, and no change of length.
- Against run 49445411392 (f56f6befe): only k581 velocities change, 2280
  notes, each traced to a correction; no note or length changes in any
  of the 73 MIDI files.  The 140 Sceaux MIDI files are byte-identical.

Local checks with LilyPond 2.26.0 from Nixpkgs, which reproduce the
contacts of the run exactly (438 rows for spring, 723 for k581 A4):

- Removing 9 forced accidentals of k581 (cello-i.ly 121 and 209,
  viola-i.ly 205, cello-iv.ly 203, violin1-iii.ly 147 and 203,
  violin1-iv.ly 131, violin2-i.ly 127 and 187) removes 16 contacts of
  accidentals with slurs in the A4 PDFs.  Removing the re-printed
  `bis!` and `ais!` of spring1.ly 87 and spring3.ly 101, 103, and 104
  removes 7, and the `fis!` of summer3.ly 152 and 154 removes 2 in the
  solo part.
- `\voiceOne` and `\voiceTwo` in place of `\stemUp` and `\stemDown` at
  summer3.ly 63, 71, 98, and 103 remove the 10 contacts of slurs with
  noteheads and dots in bars 74 to 78 of the third movement in the solo
  part.
- Removing `\shiftOn` in caromioben.ly or the `\tieUp` of bwv599.ly 114
  changes no contact; dropping the `\tieUp` of `\halsup` in bwv599.ly
  adds 10.
