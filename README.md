<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: fixes for the review of pull request 1181 (treewide/syntax), PS-chopin-25-02 layout and offset variants and the rebuilt branch with LilyPond 2.26

Engraving of PS-chopin-25-02 variants and of the 46 pieces of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181> with LilyPond
2.26.0 on `ubuntu-latest`, for the fixes of its review.  The workflow is
`.github/workflows/mutopia-fix-1181.yml`; the tooling of collection-pages
(#1176) is at 00955a7d78fc67731705287b86a063b869a6020a in the first three
runs, at 034e8f0a47ff28aa61799c01edc17962f9085ca4 in runs 50188584855 to
50232545617, at 0462a084e01ca1f3f31eed9234c846f1ed855fd6 in runs
50272024717 and 50272519188, and at
f1901d782ff0d3b93003fb665008d3002278d06f, the head of #1176 on
2026-12-18, from run 50325418144 on.  Each directory
`mutopia-fix-1181/variants/NAME` holds the piece directories of one job.

`mutopia-fix-1181/make-variant.sh` wrote the PS-chopin-25-02 variants of
the first runs: the piece at a commit, with commits reverted or
`Y-offset` entries removed (`ps-variant-edit.py`), updated with
`ps-update.sh` (convert-ly and `ps-edits.py`) and formatted with nix fmt.
`mutopia-fix-1181/mk.sh` wrote the later variants: the piece at
c03538658 with the edits of `ps-edit.py`, which removes `Y-offset`
entries and the offsets of texts, text crescendos, dynamics, and hairpins
in either syntax.  From run 50325418144 on, `mutopia-fix-1181/mkvar.sh`
wrote the variants: the piece at a commit before the update, with
commits reverted and the edits of `ed.py`, updated and formatted.
`mutopia-fix-1181/rebuild.sh` rebuilt the branch as c03538658,
`mutopia-fix-1181/rebuild-x.sh` as 2a01ead38, and
`mutopia-fix-1181/rebuild2.sh` as 9b9afaa3c, whose tree is that of
209a39040 and 89fd35106.

Each job compares the notes of each MIDI file with those of cea390b27
(run 49487172474) and each MIDI file byte for byte with that of d763cd65d
(run 49929548129), with that of c03538658 (run 50188584855) in runs
50272024717 and 50272519188, and with that of 2a01ead38 (run
50272024717) from run 50325418144 on.  Every job of every run below
passes both comparisons.  Gaps are distances between staves measured in
the PDFs with pymupdf; the A4 and letter runs give the same PDFs of
PS-chopin-25-02, which sets its own paper size.

## Runs

<https://github.com/yzhou216/runner-sandbox/actions/runs/50074148098>,
success.  `old` is d763cd65d; the others leave out 145792bee, which made the
tuplet numbers visible: `s-a` to `s-d` are the states after feeb12846,
1101a703c, 8efec87dc, and 91e17e09a, `head` the state after e0c7815b1, and
the `e-` jobs are `head` without one change.

| Job | Change from `head` | Warnings of PS-chopin-25-02 |
|---|---|---|
| s-a, s-b | earlier states | page 1 of the wfp files compressed by 1.8 (A4) and 5.7 (letter), 1840 programming errors |
| s-c | earlier state | page 1 compressed by 0.2 (A4) and 4.3 (letter), 1840 programming errors |
| s-d | earlier state | page 1 compressed by 4.7 (A4) and 8.9 (letter), no programming errors |
| head | none | page 2 of letter-chopin-25-02-wfp.ly compressed by 0.2 |
| e-dir | without 8efec87dc | none |
| e-fae | without 1101a703c | as head; PDFs identical to head |
| e-slur | without 91e17e09a | none, 1840 programming errors |
| e-y10, e-y4, e-y7 | without the `Y-offset` of bar 10, 4, or 7 | as head |

At `head` and `e-dir`, the system of bar 10 overlaps the one above (11.4
and 14.3 points in a4-chopin-25-02-wfp.ly); `e-y10` clears it.  8efec87dc
was dropped.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50132217910>,
success.  Without 145792bee and 8efec87dc: `b1` is the state after the
avoid-slur removal, `f` that with the padding and the bar 10 `Y-offset`
removed as well, `f-pad` and `f-slur` are `f` without the padding or
avoid-slur removal, and `f-y20` and `f-y63` `f` without the `Y-offset` of
bar 20 or 63.  `b1` and `f-pad` compress page 1 of the wfp files by 2.0 and
5.7 with six systems that overlap; `f-slur` has the 1840 programming
errors; `f`, `f-y20`, and `f-y63` have no warnings.  `f-y20` moves the
collision of page 2 of the wfp files to the next system (25.2 and 21.2
points); `f-y63` clears that of page 4 (76.0 and 66.1 points).

<https://github.com/yzhou216/runner-sandbox/actions/runs/50135568226>,
success.  `f` without groups of `Y-offset` entries: `g-y63` (bar 63 of the
wfp files), `g-c2` to `g-c4` (also bars 20 and 23, then 26, then 29 of the
wfp files), `g-i1` to `g-i4` (bar 63 of the wfp files and bars 20, 26,
and 29 of a4-PS-chopin-25-02-i.ly and 23, 32, and 36 of
letter-PS-chopin-25-02-i.ly, in steps).  Page 2 of the wfp files clears
only in `g-c4`, page 2 of a4-PS-chopin-25-02-i.ly only in `g-i4`, page 2
of letter-PS-chopin-25-02-i.ly in `g-i1`; page 3 of
letter-PS-chopin-25-02-i.ly does not clear.  No job has warnings.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50188557393>,
cancelled: superseded by the next push.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50188584855>,
success.  `full` is the 46 pieces at c03538658, the rebuilt head of 45
commits: all engrave, `make check-glyphs` passes, all 144 MIDI files have
the notes of cea390b27 and are identical to those of d763cd65d, and the
comparison with the published MIDI files is that of run 49929548129.  The
warnings are those of d763cd65d; PS-chopin-25-02 has none, and its gaps
show the collisions on page 2 and 4 of the wfp files, page 2 of
a4-PS-chopin-25-02-i.ly, and pages 2 and 3 of
letter-PS-chopin-25-02-i.ly, each below a system that a `Y-offset`
places.  `no-fae`, PS-chopin-25-02 before the removal of
`fixed-alignment-extra-space`, gives PDFs identical to `full`.  `g-i5`,
without the `Y-offset` entries of bars 32, 36, and 39 of
letter-PS-chopin-25-02-i.ly, clears its page 3.  `g-all`, without all 26
`Y-offset` entries, has no overlapping systems, no warnings, and the same
page counts.

The later variants are PS-chopin-25-02 at c03538658: `u` without the 17
`Y-offset` entries of 681c59ba8 (bars 20, 23, 26, 29, and 63 of the wfp
files, 20, 26, and 29 of a4-PS-chopin-25-02-i.ly, and 23, 32, 36, and 39
of letter-PS-chopin-25-02-i.ly), and the others `u` without offsets.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50228603476>,
success.  `u` clears every overlapping system: the staves of adjacent
systems on the pages that had them are 44.0 to 76.0 points apart, no other
page changes, and there is no warning.  `u-t` (without the Text calls of
bars 36, 40, and 51) leaves "do" and "sempre piano" on beams or
fingerings, since the Text offset of bar 19 lasts; `u-t2` (also bars 18
and 19) clears them.  `u-d` (without the Dynamik call of bar 45) leaves
the p of bar 45 on the beam, since the offset of bar 16 lasts.  `u-s`
(without the DynamicTextSpanner `extra-offset` overrides) clears the text
crescendos.  `u-all` combines them.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50230432298>,
success.  `v` is `u` without the offsets of `u-t2` and `u-s`; `v-d1`,
`v-d2`, and `v-d3` also remove the Dynamik calls of bars 16 and 45, then
43 and 64, then 35.  `v-d2` clears the dynamics of the wfp files; `v-d3`
changes nothing more.  `v-d3-k` also removes the 114 Keil calls.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50231167452>,
success.  `w` is `v-d2` without the Dynamik call of the pp of bar 68,
which then overlaps the arpeggio more; `w-paren` also removes the Text
call of the parenthesis of bar 1 in the i files, which still prints on
"molto"; `w-k` removes the Keil calls of `w`, and no hairpin touches a
note.  `u-dyn` is `u` without the Dynamik calls of bars 16, 43, 45, 64,
and 68.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50232545617>,
success.  `x` has each removal only in the files where a variant shows
that it causes a collision: the 17 `Y-offset` entries, the Text calls of
bars 18, 19, 40, and 51 and, in a4-chopin-25-02-wfp.ly, of bar 36, all
DynamicTextSpanner overrides, and in the wfp files the Dynamik calls of
bars 16, 43, 45, and 64.  `x-keep38` keeps the override of bar 47 in
a4-PS-chopin-25-02-i.ly, which puts "dim." of bar 66 on the notes.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50272024717>,
success.  `final` is the 46 pieces at 2a01ead38, the rebuilt head of 49
commits: all engrave, `make check-glyphs` passes, all 144 MIDI files
have the notes of cea390b27 and are identical to those of c03538658, and
the comparison with the published MIDI files and the warnings are those
of run 50188584855.  The PDFs of PS-chopin-25-02 are those of `x`, byte
for byte; the remaining collisions are the hairpins that Keil moves onto
stems and beams, the pp of bar 68 on the arpeggio, and the parenthesis of
bar 1 on "molto" in the i files.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50272519188>,
success.  `y` is PS-chopin-25-02 at 681c59ba8, before the removal of
`fixed-alignment-extra-space`, updated; its PDFs are those of `u`, byte
for byte.

From run 50325418144 on, the variants are PS-chopin-25-02 at 30cc62859
or at a later commit of the rebuilt branch, before the update, built
with `mkvar.sh`.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50325418144>,
success.  `z-k` is the piece without the 114 calls of Keil, `z-h` is
`z-k` with `\crescHairpin` before bars 41 and 49 in the update, and
`z-pp`, `z-mt`, `z-mv`, `z-po`, and `z-num` are `z-h` with the edit of
`ed.py` of that name.  The branch takes the removal of Keil, the
`\crescHairpin` edit, `pp`, `mt`, and `num`; `z-po` is the alternative
for the parenthesis of bar 1.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50327468778>,
success.  `z-hy` is `z-h` without the `Y-offset` entries of page 1 of the
wfp files, `z-hy9` without all nine `Y-offset` entries that 681c59ba8
keeps, and `z-c` a candidate head.  The branch keeps these entries.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50381641311>,
success.  `z-c0` is `z-c` with the `Y-offset` entry of bar 63 of the wfp
files kept, and the other jobs `z-c0` without one setting of the wfp
files: `ragged-last-bottom` (`z-c0-rlb`), the top space (`z-c0-top`),
the space before the title (`z-c0-bt`), the three `\break`s
(`z-c0-brk`) or the one before bar 36 (`z-c0-brk36`), the
`spacing-increment` of SpacingSpanner (`z-c0-si`), and the top or bottom
margin (`z-c0-tm`, `z-c0-bm`).  Without the `\break` before bar 36,
LilyPond compresses no page, and the branch removes it in 19a61fd12.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50423032793>,
success.  `z-d` is the candidate without the calls of Text of bars 1 and
36 and with 14. as one word, and each `z-d-k` job `z-d` with one earlier
removal kept: the calls of Keil (`kk`), the DynamicTextSpanner overrides
(`ks`), the calls of Dynamik (`kd`) or Text (`kt`),
`between-system-padding` (`kp`), the `Y-offset` of bar 10 (`ky1`) or of
the 17 systems (`ky17`), and the `\break` before bar 36 (`kb`).  `z-bf`
and `z-bf0` are the piece at bf53c2927 and at its parent, after and
before the removal of the avoid-slur override, updated.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50453440133>,
success.  `g-final` is the 46 pieces at the rebuilt head without
913748be0, `e-fin` its PS-chopin-25-02, and each other `e-` job `e-fin`
with one change undone, as the commit messages of the pull request
describe.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50455132461>,
success.  The same for the rebuilt head that keeps the `Y-offset`
entries of bar 63 of the wfp files and the call of Text of bar 36 in
a4-PS-chopin-25-02-i.ly, with `e-kd3` and `e-kfae` added.

<https://github.com/yzhou216/runner-sandbox/actions/runs/50458009352>,
success.  The same for the head 209a39040, with the calls of Finger of
bar 68 removed and `\arpeggio` attached to f' as' in the i files, and
`e-kf` and `e-ka` added.  All 46 pieces engrave, `make check-glyphs` and
`make check-pieces` pass, all 144 MIDI files have the notes of
cea390b27 and are identical to those of 2a01ead38, and the warnings are
those of run 50272024717; PS-chopin-25-02 has none, no page of it is
compressed, its staves of adjacent systems are 44.0 to 110.2 points
apart, and no text, dynamic, hairpin, or fingering prints on a note,
stem, beam, staff line, bar line, slur, or arpeggio.  The commit
messages of the PS-chopin-25-02 commits of the pull request cite the
`e-` jobs of this run.
