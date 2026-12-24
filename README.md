<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1183 at 3541cb1b8 with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>,
branch treewide/entries at 3541cb1b86ff9532e145c0e9e90565157ece4aa5 on
treewide/pitch at bf927fe0eb6c1c590b7e50265388605ff207ac12, 8 commits.
During the review the branch was restacked to
610f5e9ea1c06c575a86bc528bdca0b876f2564c on treewide/pitch at
100f18c719dd2ef62fc9a62ef6a0d9d72eb2ee90, with the same patch-ids and
messages and the same files of the four pieces.  Run 3 checks out the
restacked commits.

The workflow is .github/workflows/mutopia-review-1183.yml, and its
scripts, states, and variant patches are in mutopia-review-1183/.

## Runs

- 51539746425: run 1, every base and commit state and the variants
  k130-nocresc, op76n1-nocresc, and k130-origcresc, A4 and letter.
- 51543738213: run 2, reuses the PDFs of run 1, measures again with
  smf.py, and engraves the appearance-code variants k130-noapp,
  hallelujah-noapp, op76-n1-noapp to op76-n6-noapp, vivaldi-figs, and
  op76n1-deprecated; contact sheets, edges, and the published files.
- 51550918323: run 3, the narrow variants k130-trio, op76-n5-slurdown, and
  k130-crescdefs, and the page counts of the published files.

mutopia-review-1183/analysis/ holds the contacts at each head that are
ink contacts (distance 0 or shared area) after classify.py drops the
artifacts of the classifier: brace and bracket tips on the system start
bar, multi-measure rest bars, and slashed figures.  The diag x ledger
contacts of vivaldi-o3 are the hooks of tuplet brackets on their own
horizontal lines, also artifacts.  vdiff.py compares a variant with its
head by source line, through the patched files, and curves.py tells
slurs from ties by the source text at the nearest note head.

## Outcome

- Every head engraves with check-pieces and check-glyphs at 0.  The MIDI
  notes match the published files: k130 44 of 44, vivaldi-o3 180 of 180,
  hallelujah 5 of 5, op76-n1 to op76-n6 20 of 20 each.  Pages, new minus
  published: k130 0 to +2, vivaldi-o3 -3 to +5 (letter concerto-1 40
  against 43), hallelujah 0 to +2, op76 0 to +1.
- Every head has ink contacts that the description does not list, and
  the full scores of vivaldi-o3 put "Violone e Cembalo" past the left
  edge of the paper on the first page of each movement, 19 A4 pages and
  20 letter pages.
- The piece's own appearance code causes two of them.  k130-trio: the
  extra-offset of "Trio." in k130-lys/defs.ly puts it on the staff of
  A4 k130-viola.pdf page 3; removing it removes those 2 contacts and
  adds none.  op76-n5-slurdown: the \slurDown of ii-violin1.ily:60,
  iv-violin1.ily:81, and iv-violin2.ily:64 puts 10 slurs on naturals;
  removing it removes those 10 and adds none.
- vivaldi-figs: R2.*2 in the figures of 2/notes3.ily:412 prints two
  whole rests on concerto-2-bass.pdf page 2 and concerto-2.pdf page 21
  (letter 23); s2.*2 removes the 8 contacts, adds none, and changes no
  MIDI file.
- k130-origcresc: cresc. on the note of the -\cresc of 2007 removes the
  cresc. on the f of letter k130-violin2.pdf page 1 and adds none.
- k130-crescdefs confirms "Ignoring non-music expression" with the
  definitions of cresc in defs.ly.  k130-nocresc and op76n1-deprecated
  show that k130 and op76-n1 engrave only with \deprecatedcresc
  replaced.
