<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: fix of pull request 1178 (unfold-repeats), variants and commits engraved with LilyPond 2.26.0

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1178>,
branch treewide/unfold-repeats, at da3996558 on remaining-failures at
db7caf74b before the fix.

Runner: ubuntu-latest, LilyPond 2.26.0 from the flake of each state, with
point-and-click on.  `mutopia-fix-1178/` holds the scripts: `measure.py`,
`geom.py`, `ncompare.py`, `midipub.py`, `fetchpub.sh`, `wrap.sh`, and
`crops.py` from `mutopia/2026-12-24-review-1178b`; `natural.py` and
`compress.py` count the pages with a gap below the natural one of the
spacing settings of the state; `summary.py` compares each state with its
parent.  `gen1.py` writes `states1.json` and the patches of `variants/`;
`run.json` is the list of states of the last run.

## Runs
