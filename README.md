# Mutopia Project: fourth fresh review of pull request 1180 (treewide/other-2) at eee2d24bb, every commit and its parent engraved with LilyPond 2.26.0, ink contacts measured from the vector geometry of the PDFs

Pull request: <https://github.com/MutopiaProject/MutopiaProject/pull/1180>,
head eee2d24bb034d9d7bcdd36a0c28e6b970afeeeaf, on treewide/unfold-repeats
at c2acfd8f88ed448bcd3ef4756d13db1bed128005.

Runner: ubuntu-latest, LilyPond 2.26.0 from the flake of each commit.

`mutopia-review-1180d/` holds the workflow scripts, taken from
`mutopia/2026-12-23-fix-1180k`:

- `states.json`: each piece at the base and at each commit that changes
  it, each piece at the head with point-and-click links, and the variants,
  each a patch in `variants/`.
- `measure.py` and `geom.py`: ink contacts, gaps, pages, staves, and MIDI
  notes; `links.py`: point-and-click links.
- `compare.py`, `crops.py`, and `crops-all.sh`: each state against its
  parent, with crop sheets.
- `reproduce.sh`: convert-ly 2.26.0 and `nix fmt` on the parent of each
  update commit, against the commit.

## Runs

## Outcome

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
