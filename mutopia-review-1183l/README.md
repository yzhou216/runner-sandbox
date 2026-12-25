# Review of MutopiaProject pull request 1183 at a3b6bcd64, the head in depth

Review of MutopiaProject/MutopiaProject#1183 (treewide/entries), 33
commits 1b772e632..a3b6bcd64, under the rules of 2026-12-25.  Scripts
taken from mutopia/2026-12-25-review-1182f; `midimap.py` maps the
published MIDI names to the new ones.  LilyPond 2.26.0 of the flake of
the commit; measuring tools from nixpkgs 9166c1c57, the project's pin.

## Runs

- Run 51783408611: the 9 pieces at a3b6bcd64, A4 and letter, with
  point-and-click on; contacts, gaps, staves, pages, and MIDI notes
  (measure.py, 24 segments per curve), and the MIDI files against
  those of mutopiaproject.org (midimap.py).  All engrave; `make check`
  passes for each.  Warnings, compressed pages (staves < 5 or systems
  < 8 staff spaces, 0.02 tolerance), right-margin overruns (48 pages),
  ink past the paper (vivaldi-o3 only), and contact totals agree with
  the description; MIDI pitches and onsets match in all 349 files.
- Run 51785590991: 11 variants of a3b6bcd64 (patches/) and refine.py,
  which measures again the 636 borderline contacts and near misses
  (area under 0.01 pt^2 or distance under 0.02 pt) with 128 and 384
  segments per curve.  4 contacts of the coarse measurement are near
  misses of 0.0007 to 0.006 pt; no near miss becomes a contact.
  Removing `\italic` (k-it, n1-it, n2-it, n4-it, n6-it) or `^`
  (k-up, n2-up) leaves every text on its bar line; n6-poco leaves the
  2.09 pt overrun of the letter op76-n6 violoncello part; k-v2beam and
  k-f1b25 change no contact; k-f1b75 clears the flat on the slur of
  flute1-ii.ly:75 in the full scores, with note heads moving up to
  0.1 pt.
- Run 51786614353: the staff-size variants hal-ss, n1-ss, and n6-vcss,
  for the right-margin overruns.  hal-ss: overrun pages of
  hallelujah.pdf 1 to 3 in A4 and 0 to 3 in letter.  n1-ss: score
  overruns 2 to 5 in A4, 2 to 2 in letter, and 15 and 2 compressed
  pages added.  n6-vcss: the 2.09 pt overrun of the letter violoncello
  part goes, a 2.66 pt one comes on page 1 of the A4 part (3 overrun
  pages in the two files before and after).

## Outcome

The head matches the description in every count checked; one claim
about the MIDI durations of vivaldi-o3 is off (62 notes, all an eighth
as long, where it says 61, 1, and 1).

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
