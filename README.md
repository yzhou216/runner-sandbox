<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: fourth review of treewide/pitch (MutopiaProject#1185) at f0ef88e65, engraved with LilyPond 2.26.0 and compared with run 49925482348 of the head before, 88119ad22

The fourth review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
rewrites `treewide/pitch` from 44 to 49 commits (head f0ef88e65):

- BachJS/BWV774/bach-invention-03: the removal of the `stroke-style`
  overrides of the grace note of bar 5 is a commit of its own
  (763e9ecc4), before the update.
- HandelGF/HWV56/Messiah: 965878782 also removes the `\layout` block of
  part-reduction.ly, which sets `VerticalAlignment.max-stretch`.
- The Sceaux editions: the paper size from `-dpaper-size` in
  common/layout.ily is a commit of its own in each edition (f94284a52,
  d95dbca96, ac69fc612), and the messages of the updates of Messiah,
  Phaeton, and PremierLivre say which edits are in code the edition
  does not run.  The Messiah update also says that LilyPond 2.26 crashes
  in CDairBass with the lines of `Hara_kiri_engraver` and
  `Axis_group_engraver`, which a local engraving of CDairBass alone
  shows (status 139, status 0 without them).
- MozartWA/KV581/k581: 3d5aafafa marks the cello p in place of f in bar
  115 of the first movement; 21168c21d gives (sf) to violin 2 and (sfp)
  to the viola in bar 114, and rfz to the viola in bar 120 of the third
  movement, as the Breitkopf und Härtel source (IMSLP #19932) has them.

The tree of f0ef88e65 differs from that of 88119ad22 in five files: the
part-reduction.ly of Messiah and the cello-i.ly, viola-i.ly,
violin2-i.ly, and viola-iii.ly of k581.  04cc29cab, pushed before it,
has the same tree and differs only in the message of the Messiah update.
The sessions `mutopia/2026-12-16-review-1185` and
`mutopia/2026-12-14-pitch` hold the earlier runs; the scripts are copied
from the first into `mutopia-review-1185/`.

## Files

- `mutopia-review-1185/ftp.diff`: `git diff --binary 37e804ce2 04cc29cab
  -- ftp`, which each job applies to the tooling of `collection-pages` at
  a4f174ed9 (#1176).  Its 144 files have the same blobs at a4f174ed9 and
  at master 37e804ce2.
- `.github/workflows/mutopia-review-1185.yml`: the workflow of
  `mutopia/2026-12-16-review-1185`, comparing with run 49925482348
  (`BEFORE_RUN`), with the velocities of bach-invention-03 compared as
  well as those of k581.
- The other files are those of `mutopia/2026-12-16-review-1185`.

## Runners

ubuntu-latest, with Nix and LilyPond 2.26.0 from the flake of the tooling.

## Runs

- 50075542192 (a647bf9, tree of 04cc29cab and f0ef88e65): 27 of 27
  pieces engrave with `make check-pieces check-glyphs`, which passes.  Their MIDI notes are
  those of run 49925482348, and 20 have the published notes, the other 7
  being the known differences.  Velocities differ only in k581: in
  k581-cello.mid and the cello of k581-score.mid, 7 notes at quarter
  notes 457 to 465 go from 86 to 71 and 19 at 468 to 492 from 82 to 67;
  in k581-violin2.mid and violin 2 of k581-score.mid, the 2 notes at 452
  and 456 go from 97 to 127.  The viola changes, (sfp) and rfz, change
  no velocity, since LilyPond 2.26 gives sfp, fp, and rfz no volume.
  bach-invention-03 has the same notes and velocities.  The warnings of
  24 pieces are those of run 49925482348; BWV549prelude, bwv599, and
  Lobt each add a "Fontconfig error: No writable cache directories".
  The staff positions are the same on every page of 82 of 84 PDFs; the
  k581 score differs on A4 page 17 and letter page 18, which hold bar 120
  of the third movement, by -0.82 to 2.04 pt on A4 page 17, and engrave
  fails at this comparison.  bach-invention-03 shows no slash on the
  grace note of bar 5 in A4 or letter.  sceaux engraves the 3 main files
  with status 0, the MIDI notes of run 49925482348, 140 of 140 MIDI files
  the same byte for byte, the same warnings (81, 103, 24), and the same
  staff positions on 193, 153, and 33 pages; it fails at the comparison
  with the published MIDI as before.  sceaux-parts passes: the same
  pages and paper sizes, the same staff positions in its 22 scores, and
  the same warnings (808, 1189, 17).  ragged measures the same gaps as
  run 49925482348.

## Outcome

The pull request was pushed at 04cc29cab and then at f0ef88e65, and its
description was updated with these results.
