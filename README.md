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

- 51521388093 <https://github.com/yzhou216/runner-sandbox/actions/runs/51521388093>:
  93 states, each piece at the base and at each commit, the head with
  point-and-click links, and 14 variants; the four update commits
  reproduce.
- 51527369960 <https://github.com/yzhou216/runner-sandbox/actions/runs/51527369960>:
  the 44 `w-` variants of the appearance code near the contacts at the
  head, and their parents.  The first attempt of `w-r591` failed on a
  timeout of cache.nixos.org; attempt 2 reran it.
- 51531599044 <https://github.com/yzhou216/runner-sandbox/actions/runs/51531599044>:
  the 6 `x-` variants, which split `w-hpb4` and `w-ivcshift` and remove
  the two `\noBreak` of rach-prelude23-05 at a9d0d9f42 and 704a53ddc.

## Outcome

Not ready.  Contacts count only at distance 0 or with shared area.

- Kept appearance code whose variant removes its contact: `\slurUp` of
  bar 29 of Baba Yaga (v-brio29), the tie directions of bar 32 of Il
  Vecchio Castello (v-ivc32) and of bars 15 and 17 of Catacombae
  (v-cat15tie, v-cat17tie), the `\tieUp` of bar 102 of Fantasia
  (v-fan102), the `\forceShiftOn` before bar 29 of Il Vecchio Castello
  (x-ivca, which adds no contact), and, with layout changes, the page
  breaks of movement 4 of HWV370 (w-hpb4) and the system padding of
  Erlkoenig_alt (w-erla).
- 247f09780: only the two `\noBreak` cause the over-full system and the
  contacts (v-rach-nb; v-rach-b59 is byte for byte the same), from
  597f8bc04 on (w-rnb1); at 704a53ddc their removal also removes the
  slur on the rest that 38a6aa3c8 removes (x-nb10).
- 23717781d: neither it nor its parent engraves with LilyPond 2.26.0.
- 76cb3cb5f and 8b77131a0: the contact stays without the code.

<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->
