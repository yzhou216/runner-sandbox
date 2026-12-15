<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: engrave the 35 pieces of the Guile list with LilyPond 2.26.0

This session engraved the 35 pieces of `mutopia/lists/guile.tsv` (branch
`mutopia/2026-12-14-fix-plan`) with LilyPond 2.26.0 and the build tooling of
MutopiaProject#1176, for the pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1189>.  The last run
used collection-pages at 844f1415d; the earlier runs used a4f174ed9.

`mutopia-guile/` holds the piece list, a snapshot of the piece directories of
the branch, and `compare-midi.py`.  The last snapshot comes from the merge of
treewide/guile into collection-pages, as that removes the Makefile links of the
Rachmaninoff preludes, which the build of 844f1415d cannot follow.  The workflow
`.github/workflows/mutopia-guile.yml` checks out MutopiaProject at the tooling
commit, copies the snapshot over it, runs `make check-pieces check-glyphs` in
the Nix development shell, compares the engraved MIDI with the published MIDI,
and uploads the logs, metadata, and outputs as the `evidence-*` artifacts.

## Runners

One `ubuntu-latest` job per set of files, with Nix from
cachix/install-nix-action.

## Outcome

At e5707c059 of treewide/guile, merged into collection-pages at 844f1415d
(run 49540445904):

- All 35 pieces engrave, and check-glyphs passes.
- The MIDI notes, compared by onset and pitch, of all 389 engraved MIDI files
  are the same as in run 49485199914, the version of the branch before the
  appearance code was removed.
- Against the published MIDI files, 14 pieces have the same notes, 19 differ,
  and Clementi and debussy-L117-prels have no engraved MIDI.
- On master, all 35 pieces fail (run 49447828451).

## Runs

| Run | Result | Files |
|---|---|---|
| 49329646146 | failure | first fixes of the 35 pieces |
| 49331615004 | failure | format, lyricsto, clef examples, image paths |
| 49390413670 | failure | lyricsto order, scoreTweak, lwv43 page breaking |
| 49393048801 | failure | lwv71 conversion and smallNotes |
| 49395135178 | success | Hara_kiri_engraver, figured bass accidentals |
| 49443198517 | success | Clementi paragraph indent |
| 49444953814 | success | bwv0036b conversion |
| 49447828451 | failure | master, which fails as expected, and the branch, which engraved |
| 49485199914 | success | branch with the ported appearance code |
| 49534225704 | success | branch without the added appearance code |
| 49536931354 | failure | the same with the tooling at 844f1415d, which fails on the Makefile links of the Rachmaninoff preludes |
| 49538339643 | success | the same with the tooling at 844f1415d, from the merge into collection-pages |
| 49540445904 | success | the same with the LilyPond files reformatted with ly reformat, as in the pull request |

Runs are at `https://github.com/yzhou216/runner-sandbox/actions/runs/<run>`.
