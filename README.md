<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: fix of pull request 1178 (unfold-repeats), variants and commits engraved with LilyPond 2.26.0

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1178>,
branch treewide/unfold-repeats, at da3996558 on remaining-failures at
db7caf74b before the fix; restacked to 515a2f7a3 on f060ae2df, with the
same patches, during the fix.

Runner: ubuntu-latest, LilyPond 2.26.0 from the flake of each state, with
point-and-click on.  `mutopia-fix-1178/` holds the scripts: `measure.py`,
`geom.py`, `ncompare.py`, `midipub.py`, `fetchpub.sh`, `wrap.sh`, and
`crops.py` from `mutopia/2026-12-24-review-1178b`; `natural.py` and
`compress.py` count the pages with a gap below the natural one of the
spacing settings of the state; `summary.py` compares each state with its
parent.  `gen1.py` and `gen2.py` write `states1.json`, `states2.json`, and
the patches of `variants/`; `gen3.py` writes the states of rounds 3 and
4 (`states3.json`, `states4.json`), `commits.json`, and the patches of
`commits/`, one state of each piece at each commit of the fixed branch
that changes it.  `build.py` and `lib.py`
make the commits of the fixed branch.  `strict.json` and `strict/` hold
the merge of the fixed branch into strict-ci for
`.github/workflows/mutopia-fix-1178-strict.yml`.  `states5.json`,
`commits5/`, and `variants5/` hold round 5, and `states6.json` and
`commits6/` round 6.  `gen7.py` to `gen17.py` write the states of
rounds 7 to 17 (`statesN.json`, `commitsN/`, and `variantsN/`), from
`r8config.json` to `r17config.json` where a round has one; `extra10.py`
writes, from round 10 on, the ink past the end of the staff lines
(`overrun.tsv`) and the contacts of clef digits (`clefdigit.tsv`) of each
state.  `run.json` is the list of states of the last run.

## Runs

1. <https://github.com/yzhou216/runner-sandbox/actions/runs/51591711558>:
   round 1, 246 states at da3996558: the 46 pieces, the removal of
   fingeringOrientations from 35 pieces, the appearance code near the
   contacts of solace, maple, chopin_valse_op64_no1, KV447, KV495, and
   op149-5, -7, -8, -10, and the spacing settings of the pieces with
   compressed pages, alone and in combinations.  Every job passed.
2. <https://github.com/yzhou216/runner-sandbox/actions/runs/51637114443>:
   round 2, 95 states: every subset of the spacing settings of op149-3,
   the pairs, the triples with sgd and ssp, and all seven settings of
   diabeli.op149.1, the subsets of op149-25, on top of the removal of
   fingeringOrientations, and each layout setting of maple on top of
   \voiceOne.  Every job passed.
3. <https://github.com/yzhou216/runner-sandbox/actions/runs/51640578981>:
   round 3, 115 states, each piece at each commit of an earlier order of
   the fixed branch (sandbox commit 4e7f64aa), with the fingering removals
   before the layout commits of the original branch.  The 3 expected
   states fail (op149-6, KV447, and KV495 at the first commit); every
   other state engraves.  The markup-system-spacing commit of op149-21
   fixed nothing in that order, so the branch went back to the original
   order of its first nine commits.
4. <https://github.com/yzhou216/runner-sandbox/actions/runs/51640579136>:
   strict check of the merge of the fixed branch (final tree 8bb7ed243,
   the same in both orders) into strict-ci at 4c9734611: `make
   --keep-going check` with LC_ALL=C for the 46 pieces exits 0, with an
   empty `build/failed.txt` and `build/glyphs.txt`; the only messages in
   the piece logs are the 4 cyclic-dependency programming errors of
   beethoven_rondo_op129.
5. <https://github.com/yzhou216/runner-sandbox/actions/runs/51644941110>:
   round 4, 115 states, each piece at each commit of the fixed branch in
   its final order (sandbox commit b137ae9f).  The 3 expected states fail
   (op149-6, KV447, and KV495 at the first commit); every other state
   engraves.
6. <https://github.com/yzhou216/runner-sandbox/actions/runs/51646659648>:
   strict check of the merge of the final tree 45a136276 into strict-ci
   at 4c9734611 (merged tree 3476e9dea): `make --keep-going check` exits
   0, with an empty `build/failed.txt` and `build/glyphs.txt`; the only
   messages in the piece logs are the 4 cyclic-dependency programming
   errors of beethoven_rondo_op129.
7. <https://github.com/yzhou216/runner-sandbox/actions/runs/51680025022>:
   round 5, solace at each of its 5 commits after the rest commit also
   removed the comment above the rest, and op149-10 and op149-14 at the
   parent of their basic-distance commits without markup-system-spacing
   #'padding.  Every job passed.
8. <https://github.com/yzhou216/runner-sandbox/actions/runs/51682409490>:
   round 6, op149-10 at the fingeringOrientations commit and at the
   marcato commit, which now changes only the three marcatos of
   secondoUp.  Every job passed.
9. <https://github.com/yzhou216/runner-sandbox/actions/runs/51682409443>:
   strict check of the merge of the final tree 35687d612 into strict-ci
   at 4c9734611 (merged tree 8d5f68fb0): `make --keep-going check` exits
   0, with an empty `build/failed.txt` and `build/glyphs.txt`; the piece
   logs hold the 4 cyclic-dependency programming errors of
   beethoven_rondo_op129 and, in that of brahms-vals9, "Fontconfig
   error: No writable cache directories" of the runner.
10. <https://github.com/yzhou216/runner-sandbox/actions/runs/51719600831>:
    round 7, the narrowed fingeringOrientations commits, the removal of
    each kept `\set`, and the spacing settings one at a time after them.
    Every job passed.
11. <https://github.com/yzhou216/runner-sandbox/actions/runs/51726288864>:
    round 8, op149-13, op149-21, solace, diabeli.op163.s1-1, s1-2, and the
    new spacing commits.  Every job passed.
12. <https://github.com/yzhou216/runner-sandbox/actions/runs/51757292925>:
    round 9, the pieces whose commits changed after rounds 7 and 8, at
    tree 80ec486bd.  It failed: the measurement took an unpinned nixpkgs.
13. <https://github.com/yzhou216/runner-sandbox/actions/runs/51758896642>:
    round 9 again, with the nixpkgs of the measurement pinned to
    1e69be93f906 of rounds 1 to 8.  Every job passed.
14. <https://github.com/yzhou216/runner-sandbox/actions/runs/51760448774>:
    strict check of tree 80ec486bd merged into strict-ci at 4c9734611
    (merged tree addec5192): `make --keep-going check` exits 0, with an
    empty `build/failed.txt` and `build/glyphs.txt`; the only messages in
    the piece logs are the 4 cyclic-dependency programming errors of
    beethoven_rondo_op129.
15. <https://github.com/yzhou216/runner-sandbox/actions/runs/51762013553>:
    round 10, the directions of markups and dynamics and a manual beam at
    the contacts of the head, the ink past the end of the staff lines,
    and the contacts of clef digits.  Every job passed.
16. <https://github.com/yzhou216/runner-sandbox/actions/runs/51764784550>:
    round 11, font commands, the extra-offsets of dynamics and hairpins of
    DiabelliA/O163, a dash period of KV447, a spanner style of op149-19,
    and the `\voiceFour` of Fischer_EratoAllemande.  Every job passed.
17. <https://github.com/yzhou216/runner-sandbox/actions/runs/51795040634>:
    strict check of tree 6ce10da9b merged into strict-ci at 4c9734611
    (merged tree a8431c288), with the same result as run 14.
18. <https://github.com/yzhou216/runner-sandbox/actions/runs/51796528668>:
    round 12, KV447 without its ragged settings, `short-indent`, or staff
    size.  Every job passed.
19. <https://github.com/yzhou216/runner-sandbox/actions/runs/51798118451>:
    round 13, op149-7 at its new spacing commit, its parent, and the head.
    Every job passed.
20. <https://github.com/yzhou216/runner-sandbox/actions/runs/51798118436>:
    strict check of tree fc0e58598 merged into strict-ci at 4c9734611
    (merged tree 24fd25cc5), with the same result as run 14.
21. <https://github.com/yzhou216/runner-sandbox/actions/runs/51800218706>:
    round 14, op149-10, op149-14, and op149-21 with
    `markup-system-spacing` removed first, at each of their commits.
    Every job passed.
22. <https://github.com/yzhou216/runner-sandbox/actions/runs/51800218683>:
    strict check of tree 0437ed5d3 merged into strict-ci at 4c9734611
    (merged tree 5fdea3acf): `make --keep-going check` exits 0, with an
    empty `build/failed.txt` and `build/glyphs.txt`; besides the 4
    cyclic-dependency programming errors of beethoven_rondo_op129, the
    log of op149-14 holds the warnings of its compressed page 3, and that
    of brahms-vals9 "Fontconfig error: No writable cache directories" of
    the runner.
23. <https://github.com/yzhou216/runner-sandbox/actions/runs/51802941983>:
    round 15, op149-14 after `markup-system-spacing` without each
    combination of its other spacing settings and `ragged-bottom`, with
    and without its fingeringOrientations.  Every job passed.
24. <https://github.com/yzhou216/runner-sandbox/actions/runs/51830897717>:
    round 16, op149-14 at its basic-distance, staff padding, and
    fingeringOrientations commits, and at the head.  Every job passed.
25. <https://github.com/yzhou216/runner-sandbox/actions/runs/51830897722>:
    strict check of tree 61d897a5f merged into strict-ci at 4c9734611
    (merged tree 49c9a4c8f), with the same result as run 14.
26. <https://github.com/yzhou216/runner-sandbox/actions/runs/51833231747>:
    round 17, cancelled by the push of run 27.
27. <https://github.com/yzhou216/runner-sandbox/actions/runs/51833605625>:
    round 17, the head of op149-10 with `-^` for a `^^`, of op149-14
    without the `_` of two markups, and of op149-21 without its staff
    padding or its `DynamicTextSpanner` style.  Every job passed.
