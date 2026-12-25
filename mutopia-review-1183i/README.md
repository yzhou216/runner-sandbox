# Review of MutopiaProject pull request 1183 at d5b5f6480, commit by commit

Fresh review of MutopiaProject/MutopiaProject#1183 (treewide/entries), 32
commits 1b772e632..d5b5f6480, under the rules of 2026-12-25 with the
coordinator's cases up to 09:20Z.  Scripts taken from
mutopia/2026-12-25-review-1182f.  All jobs on ubuntu-latest with LilyPond
2.26.0 of the flake of each commit, A4 and letter, point-and-click on.

## Runs

- Run 51747531826: cancelled; the measuring environment of the latest
  nixpkgs failed to build PyMuPDF.  The tools now use nixpkgs 9166c1c57,
  the revision of the project's flake.lock.
- Run 51748615840: every piece at the base and at each commit that
  touches it (43 states), variants k-v2beam (no manual beams at
  violin2-i.ly:49-54 of k130), v-q256 (no `?` at 3/notes3.ily:256 of
  vivaldi-o3), and n5-v2sd (only the `\slurDown` of iv-violin2.ily:64 of
  op76-n5 removed, at 6f2bb4a2c); `nix fmt` at each commit, clean, and
  lint-commits, all ok.  Every message's counts of contacts, pages,
  compressed pages, warnings, and MIDI match, matched by source line.
  k-v2beam and v-q256 change no contact; n5-v2sd clears the natural of
  iv-violin2.ily:67 on the slur in score.pdf, both sizes.
- Run 51777274109: variants at the head without `\italic` (k130, op76-n1,
  n2, n4, n6), without `^` (k130 violin2-ii.ly:9 and :153, op76-n2 iii,
  op76-n1 "arco"), and without the kept `!` of op76-n1 and op76-n6.
  n1-bang clears the 8 natural-on-slur contacts of iv-viola.ily:141 and
  iv-violin1.ily:142 (the `!` forces them); n6-bang is byte-identical;
  n1-arco clears the "arco" of iv-violoncello.ily:234 on the bar line,
  letter score page 15; no `\italic` variant clears a text-on-bar-line
  contact (other letters of the same text touch).
- Run 51779315004: n3-bang39, op76-n3 without the `!` of es at
  iv-violin1.ily:39, which clears its flat on the slur, A4 score page 12
  (area 0.0001 pt^2).

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
