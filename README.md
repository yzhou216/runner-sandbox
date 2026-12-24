<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1189 (treewide/guile) at da32ec27d and aa02afd30: review engravings, per-commit states, collisions by grob, update reproductions, and strict check with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1189> at
head da32ec27d on base adc5a9c23 (treewide/sceaux-2.26).  During the review
the stack was restacked: the head became aa02afd30 on a996d09d3, with the
same 98 patches and byte-identical piece directories, so runs 6 and 7 redo
only the strict check at aa02afd30.  All jobs ran on `ubuntu-latest` with
LilyPond 2.26.0 from the flake of the commit under test, on A4 and letter,
in the C locale.

## Layout

- `.github/workflows/mutopia-review-1189.yml`: jobs `setup`, `engrave`
  (matrix from `mutopia-review-1189/run.txt` and `jobs.json`), `reproduce`
  (5 shards), and `check`.
- `mutopia-review-1189/engrave.sh`: checks out a commit, applies variant
  patches, optionally converts each piece as the update does and applies the
  hand edits of the update (`convert` and `post`), runs
  `make pieces`, then a second, colored LilyPond pass of each score.
- `mutopia-review-1189/color.scm`: gives each grob a 24-bit color and
  writes a table of grobs; it paints `\whiteout` backgrounds white, as a
  plain run does.
- `mutopia-review-1189/scan.py` and `classify.py`: exact outlines of each
  colored grob, contacts at distance 0 or shared area, classified as normal
  or collision; ink past the paper edge; colored against plain layout.
- `mutopia-review-1189/reproduce.sh` and `convert.sh`: convert-ly 2.26.0
  `--edit` and `nix fmt` of a piece, as each update commit claims.
- `mutopia-review-1189/patches/`: variant patches (`v-`, `v4-`, `v5-`),
  hand edits of updates (`h-`, `clementi-hand.patch`), and prerequisite
  commits (`pre-`).

## Runs

- 51521409988: test run.
- 51523324629 (run 1): base, head, and each PR commit, 80 jobs; update
  reproductions; strict check (merge into strict-ci 547004955, 35 piece
  directories from the head, `make --keep-going check`, exit status 0).
- 51527059110 (run 2): bwv0036b, Clementi, and appearance-code variants;
  Clementi commits converted with the hand edits of 821ee65c6.
- 51528395638: cancelled.
- 51529123699 (run 3): converted states of the commits of rach-01,
  Semiramide_riconosciuta, lwv43, lwv71, and the Couperin pieces; colored
  head of Clementi and LVB after the `\whiteout` fix.  Its last job,
  u-lwv71-b6cc8b1b8, was cancelled by the push of run 4.
- 51532722988 (run 4): grouped appearance-code variants and page-layout
  variants; lwv43 and Couperin states with the verInv removal applied first.
- 51564365906 (run 5): rach-prelude23-04 without its TupletBracket
  overrides; bwv0036b without the staff size and the system counts.
- 51565799320 (run 6): strict check at aa02afd30; failed before the
  check, as strict-ci 945bd2136 already holds aa02afd30 and the merge
  commit was empty.
- 51566030630 (run 7): the same check, allowing the empty merge commit.

## Outcome

- Strict check: run 1 at da32ec27d (merged into strict-ci 547004955),
  `make --keep-going check` exit status 0.  Run 7 at aa02afd30
  (strict-ci 945bd2136 already holds it; empty merge): exit status 0.
- Every update commit reproduces with convert-ly 2.26.0 and `nix fmt` from
  its parent, apart from the hand edits its message lists.
- Per-commit states confirm the messages, except where the review report
  says otherwise (lwv43 and Couperin order, counts in three Clementi
  messages, and "stops" in the lwv43 `\pageBreakHack` commit).
- Contacts at the head by the colored pass: 7626 (A4) and 7652 (letter).
  The colored and plain PDFs agree within 0.05 pt, except a few pages of
  Clementi and LVB that differ by 0.1 to 0.5 pt.
- Variants show problems caused by the pieces' own appearance code:
  bwv0036b staff size and system counts, Clementi lessons 37 and 44
  Mark_engraver (each mark printed twice), HallRB ragged-last-bottom,
  debussy-L117-prels forced breaks, lwv71 minimal-breaking, and contacts
  from tweaks in sonate, sonate2, bwv542, bwv652, bwv660, bwv769, bwv853b,
  rach-prelude23-01, -04, -06, and debussy-L117-prels.
- Not caused by the code tested: the rach-prelude23-04 TupletBracket
  programming errors (3 + 3 per paper without the overrides), lwv43 forced
  breaks, and the Rameau, Clementi, and Porpora minimal-breaking.
