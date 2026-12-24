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
`.github/workflows/mutopia-fix-1178-strict.yml`.  `run.json` is the list
of states of the last run.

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
