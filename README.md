<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: sixth review of treewide/pitch (MutopiaProject#1185) at 7b7e884ec, engraved with LilyPond 2.26.0 and the tooling of #1176 at 941f9ab09, compared with 66a9f6535, with a collision scan of k581

The sixth review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
rewrites `treewide/pitch` in place, 49 commits (head 7b7e884ec, before
66a9f6535), all in MozartWA/KV581/k581:

- f1b143d1b, in place of b00136bba: 26 corrections of the dynamics
  after the source (24 dynamics and 2 hairpins) in place of 6, each
  with its bar and page in the message.
- 99d74577e, in place of 43d46984d: also removes the unused Scheme lists
  `\parentCresc`, `\parentDecresc`, `\decresc`, `\staccato`, and
  `\legato` from defs.ly.
- 2e560dafd, in place of c1addddc3: no double space where `\lowerText`
  was in bar 57.

## Sixth review

- `mutopia-review-1185/ftp.diff`: `git diff --binary 37e804ce2 7b7e884ec
  -- ftp`, applied to the tree of 941f9ab09, which differs from
  d94bb86f5 under ftp/ only in ftp/ftp.mk.
- `.github/workflows/mutopia-review-1185.yml`: `TOOLING` 941f9ab09,
  `BEFORE_RUN` 50271513465, and a step of the engrave job that scans
  every page of the k581 PDFs of both runs for collisions
  (`mutopia-review-1185/collide.py`, which rasterizes glyphs, text,
  stems, beams, slurs, hairpins, staff lines, and bar lines separately
  and reports where two of them share ink) and measures the staff gaps
  of the k581 scores against 17.25 pt (5 staff spaces at staff size
  13.8).

Runs:

- 50421257988 (0b11ac8, tree of 66a9f6535 on 941f9ab09), compared with
  run 50271513465: the same MIDI notes and k581 velocities, the 140
  Sceaux MIDI files identical byte for byte, the same staff positions,
  and the same warnings but for one more "Fontconfig error: No writable
  cache directories" in bwv599.  sceaux fails at the comparison with the
  published MIDI, as before.
- 50453893688 (217accf, tree of 7b7e884ec on 941f9ab09), compared with
  run 50271513465: the same MIDI notes; velocities differ in 8 MIDI
  files of k581 only (65 of the 73 files of the pieces have the same
  velocities as run 50421257988): violin 1, first movement, bars 141-143
  (17 notes, louder), viola bar 99 (16 notes, 69 to 66), violin 1,
  second movement, bar 49 (97 to 101), clarinet, third movement, bars
  0-2 (5 notes, 62 to 66), viola, third movement, bar 24 (69 to 54).
  Staff positions differ only in the k581 score, A4 pages 3, 4, 5, 7, 8,
  and 16 and letter pages 3, 5, 6, 8, 10-13, and 17, each from a
  correction; letter pages 10-13 from the fp of the cello in bar 187,
  confirmed by a local engraving without it.  The same warnings; k581
  has none.  The collision scan finds no new contact involving a
  corrected dynamic; no k581 score page is compressed (letter page 10
  was, at 16.1 pt).  engrave fails at its comparison of staff positions
  and sceaux at the comparison with the published MIDI, as expected.

The pull request was pushed at 7b7e884ec and its description updated
with these results; CI (lint 50453919665, check 50453919532) passed.

# Fifth review of treewide/pitch at 66a9f6535, engraved with LilyPond 2.26.0 and the tooling of #1176 at d94bb86f5, compared with f0ef88e65 engraved the same way

The fifth review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
rewrites `treewide/pitch` in place, 49 commits (head 66a9f6535, before
f0ef88e65):

- HandelGF/HWV56/Messiah: the update (e05ea7902) also converts `-dpart`
  to a symbol in Haendel/Oratorio/Messiah/common.ily, where it chooses
  the page breaking and the global staff size, so that the vocal,
  vocal-keyboard, and keyboard parts have the staff size 16 and the
  vocal and vocal-keyboard parts optimal breaking.
- MozartWA/KV581/k581: the six corrections of the dynamics after the
  source are one commit in the old syntax (b00136bba), now with the (sf)
  of the first eighth of violin 2 and the viola in bar 115; the
  restoration of defs.ly (43d46984d) only converts; c1addddc3 removes
  the `\lowerText` before the `\cresc` of bar 57.
- The messages of the paper-size commits, of the updates of the Sceaux
  editions, of the PremierLivre beams, and of spring and summer.

## Files

- `mutopia-review-1185/ftp.diff`: the changes of the branch under ftp/,
  `git diff --binary 37e804ce2 66a9f6535 -- ftp` applied to the tree of
  MutopiaProject d94bb86f5 with `git apply --3way`, as a diff from
  d94bb86f5.  12 of its 144 files differ between 37e804ce2 and
  d94bb86f5 in the header fields `mutopiatitle` and `mutopiaopus` only
  (838c8aa59); the patch applies cleanly.
- `.github/workflows/mutopia-review-1185.yml`: the workflow of the
  fourth review with `TOOLING` d94bb86f5, the status of a piece read
  from its metadata in Scheme (`build/meta/PIECE.scm`), and `BEFORE_RUN`
  the run of the same tooling on f0ef88e65.
- `mutopia-review-1185/sceaux-parts.txt`: also the main files of
  Messiah and Phaeton with `-dpaper-size=letter`.

## Runners

ubuntu-latest, with Nix and LilyPond 2.26.0 from the flake of the tooling.

## Runs

- 50231540516 (e15ce3e, tree of f0ef88e65 on d94bb86f5), compared with
  run 50075542192 (the same tree with the tooling at a4f174ed9): the
  MIDI notes and velocities of the 73 MIDI files of the 27 pieces, the
  140 MIDI files of the Sceaux editions, and the staff positions of
  every score are the same.  The warnings are the same but for bwv599,
  whose lines are 2 lower after 838c8aa59, and BWV549prelude and Lobt,
  which lose a "Fontconfig error: No writable cache directories".  The
  letter main files of Messiah and Phaeton engrave on 197 and 159 letter
  pages.  sceaux fails at the comparison with the published MIDI as
  before, and sceaux-parts at its comparison, since run 50075542192 had
  no letter main files of Messiah and Phaeton.
- 50271513465 (e314006, tree of 66a9f6535 on d94bb86f5), compared with
  run 50231540516: the same MIDI notes; velocities differ only for the
  viola note at quarter note 456 of k581 (66 to 88, in k581-viola.mid
  and k581-score.mid), with the new (sf) of bar 115.  The staff
  positions differ only on A4 page 6 of the k581 score (from bar
  115) and in the vocal, keyboard, and vocal-keyboard parts of Messiah,
  which now have a staff space of 3.98 pt in place of 4.48 pt, as in
  the published PDFs, and 92, 73, and 187 pages in place of 121, 79, and
  243.  The vocal and vocal-keyboard parts lose their 67 programming
  errors "found a page-turnable place which was not breakable" each;
  the other warnings are the same.  ragged measures the same gaps.
  engrave and sceaux-parts fail at their comparison of staff positions,
  and sceaux at the comparison with the published MIDI, as expected.

## Outcome

The pull request was pushed at 66a9f6535 and its description updated
with these results.
