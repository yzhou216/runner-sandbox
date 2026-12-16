<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1180 (treewide/other-2), engraving and MIDI with LilyPond 2.26

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1180>.
Each job of `.github/workflows/mutopia-review-1180.yml` runs on
ubuntu-latest (x86_64-linux) with LilyPond 2.26.0 and the tooling of
collection-pages (MutopiaProject/MutopiaProject#1176) at 11009e078.  It
engraves the snapshot of one variant under
`mutopia-review-1180/variants/VARIANT/ftp`, lists the warnings of each
piece, and compares the note events (onset and pitch) of each MIDI file
with those of 19f1c9955, the head of the pull request before the review,
from the engrave-branch artifact of run 49488082008.  The variants `head`
and `final` also compare with the published MIDI.  The tooling has no
per-piece Makefile, so the job deletes the dangling Makefile links of
master in the snapshots.

## Variants

| Variant | Pieces | Change against `head` |
|---|---|---|
| head | all 13 | none: the rebuilt branch before the cleanup commits |
| rach-a | rach-prelude23-05 | remove `page-count = #6` |
| rach-b | rach-prelude23-05 | rach-a, and remove `\breaks` from the score |
| rach-c | rach-prelude23-05 | rach-b, and remove the `\break` of the dynamics |
| fan-a | Fantasia | remove `forced-distance` of PianoStaff |
| fan-b | Fantasia | remove the Dynamics and PianoStaff context definitions of the layout |
| fan-c | Fantasia | remove the extra-offset overrides of the Dynamics context |
| fan-d | Fantasia | remove the two `\break` of Fantasia.ly |
| hwv-a | hwv370 | remove `forced-distance`, `tupletNum`, `noTupletNum`, and the use of `\noTupletNum` |
| tit-a | Titelouze-Conditor_alme_siderum-1er_verset | remove `forced-distance` |
| final | all 13 | the pull request at 8240dc212 (tree of fe697192e) |
| split | all 13 | the pull request at a9a506078: final without the two paper settings of Erlkoenig_alt.ly |
| hwv370-violin-master | hwv370 | master 37e804ce2, with a `scores` file that lists only HWV370-violin.ly |
| padding | all 13 | the pull request at d394c212e: split with `between-system-padding` of Erlkoenig_alt.ly kept, as convert-ly writes it; 8240dc212 without `system-system-spacing = #0.1` |

From run 49748427567 on, the engrave job compares the MIDI notes with
those of 8240dc212, the engrave-final artifact of run 49705143777, and the
hwv370-violin job engraves variant hwv370-violin-master and fails unless
LilyPond aborts on the assertion of LilyPond issue 6175.

From run 49804336598 on, the engrave job also compares each MIDI file
byte for byte with that of a9a506078, the engrave-split artifact of run
49748427567, with `compare-bytes.sh`, and the hwv370-violin job is gone.

## Runs

- 49701945809: the head and rach jobs failed at the copy of the snapshot,
  on the dangling Makefile links of master.  The fan, hwv-a, and tit-a
  jobs succeeded.
- 49702553858: all jobs succeeded.  Every variant has the same MIDI notes
  as 19f1c9955.
  - head: 12 of 13 engraved, only HaydnFJ/O76/op76-n1 fails, check-glyphs
    passes.  Fantasia compresses pages 3, 9, and 13 of the A4 score and
    13 of the 17 pages of the letter score.
  - rach-a: no warnings, 7 pages for A4 and letter.  rach-b and rach-c:
    no warnings, 6 pages for A4 and 7 for letter.
  - fan-b: only "already have slur" (10) and the beam slope warning (2),
    16 pages for A4 and 17 for letter.  fan-a, fan-c, and fan-d still
    compress pages.
  - hwv-a: only the bar check warnings at line 13 of HWV370-violin-2.ly
    and HWV370-violin-4.ly (8 each).
  - tit-a: no warnings.
- 49705143777, variant final: 12 of 13 engraved, only op76-n1 fails,
  check-glyphs passes.  The 43 MIDI files have the same notes as
  19f1c9955.  Against the published MIDI, 8 of the 12 pieces are the
  same; HWV370, Fantasia, rach-prelude23-05, and Erlkoenig_alt differ, as
  described in the pull request.  The remaining warnings are the HWV370
  bar checks (8 each) and the Fantasia slur (10) and beam slope (2)
  warnings.
- 49748427567, after a second review: both jobs succeeded.
  - split: 12 of 13 engraved, only op76-n1 fails, check-glyphs passes.
    The 43 MIDI files have the same notes as 8240dc212.  Against the
    published MIDI, 8 of the 12 pieces are the same, as for final, and
    the warnings are those of final.  Erlkoenig_alt has 7 pages for A4
    and letter, with the default space between systems; at 8240dc212,
    `system-system-spacing = #0.1` left almost none.
  - hwv370-violin-master: HWV370-violin.ly of master, engraved on its
    own, aborts with "page-breaking.cc:1125: ... Assertion `my_index ==
    0' failed", and the piece has no files.
- 49804336598, after a third review: the engrave job succeeded.
  - padding: 12 of 13 engraved, only op76-n1 fails, check-glyphs
    passes.  The 43 MIDI files are byte for byte identical to those of
    a9a506078 and have the same notes as 8240dc212.  Against the
    published MIDI, 8 of the 12 pieces are the same, and the warnings
    are those of final.  Erlkoenig_alt has no warnings and 7 pages for
    A4 and letter.  Between the bottom staff line of one system and the
    top line of the next, measured with pymupdf, its systems are 6.4 to
    19.4 staff spaces apart for A4 and 5.5 to 14.3 for letter, against
    7.0 to 19.4 and 6.6 to 15.4 for split and 2.4 to 5.6 for final.

## Outcome

The pull request was rebuilt with cleanup commits for HWV370 (hwv-a),
Fantasia (fan-b), rach-prelude23-05 (rach-a), and Titelouze (tit-a),
and pushed as 8240dc212.

After a second review, Erlkoenig_alt was split into four commits (remove
the two paper spacing settings, remove the page break at the start of the
score, convert-ly, rewrite six crescendos and decrescendos), with the
paper settings removed before convert-ly, and the pull request was pushed
as a9a506078 (variant split).  Its MIDI notes match 8240dc212, and master's
HWV370-violin.ly alone aborts on the assertion of issue 6175.

After a third review, the first Erlkoenig_alt commit removes only
`between-system-spacing`, and convert-ly translates
`between-system-padding` in the update commit.  The pull request was
pushed as d394c212e (variant padding).  The experiments job of run
49283051981 of session mutopia/2026-12-14-other-2 (`hwv370-a`) shows that
LilyPond 2.26.0 writes all eight MIDI files of master's HWV370 before it
aborts, with the same notes as d394c212e.
