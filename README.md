<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Head-first review of MutopiaProject #1189 (treewide/guile) at da32ec27d

Fresh review of the 98 commits adc5a9c23..da32ec27d of
MutopiaProject/MutopiaProject#1189, 35 pieces, on ubuntu-latest with the
build of each state (build-aux/engrave-piece.sh, LilyPond 2.26.0 of the
flake), A4 and letter, `LC_ALL=C`, with point-and-click links for the
contact scan.  Scripts in `mutopia-review-1189b/`.

## Runs

- 51565479945 (workflow `mutopia review 1189b`), success: 143 engrave
  jobs (base adc5a9c23 and every commit of each piece,
  `mutopia-review-1189b/states.json`), reproduce (convert-ly 2.26.0 and
  `nix fmt` of the parent of each update commit; `nix fmt` at each
  commit), strict (`make --keep-going check` with `LC_ALL=C` for the 35
  pieces on strict-ci 945bd2136 with the piece directories of the head),
  and compare (each state against its parent).
  - Every state from each piece's first engraving commit on has status ok;
    30 non-update commits neither engrave nor have a parent that does.
  - The strict check passes.
  - `nix fmt` changes nothing at any commit; every update reproduces apart
    from the hand edits its message lists.
- 51567707861 (workflow `mutopia review 1189b variants`), failure: the
  variant workflow applied `../$SESSION/$PATCH`, which repeats the
  directory name; the subagent branches below use `../sandbox/$PATCH`.

Variants of the head ran on per-group branches of this session:

- `mutopia/2026-12-24-review-1189b-a` (organ pieces): 51568519367,
  51570911512, 51575523541, 51576786448.
- `mutopia/2026-12-24-review-1189b-b` (bwv0036b, WTC, LVB): 51570558321,
  51574216492.
- `mutopia/2026-12-24-review-1189b-c` (Clementi): 51570749757,
  51574861943, 51577604283.
- `mutopia/2026-12-24-review-1189b-d` (Couperin, Rameau): 51569216674,
  51571316407.
- `mutopia/2026-12-24-review-1189b-e` (Debussy, HallRB, Rachmaninoff,
  Reger): 51574808957, 51577583579.
- `mutopia/2026-12-24-review-1189b-f` (lwv43, lwv71, Porpora):
  51570884550, 51575393714, 51581329950.

## Outcome

Not ready.  At the head, unlisted warnings remain (Guile
"`vspace-markup' imported from both" in 10 pieces, "no \version
statement found" in 10 pieces, beam-slope warnings in bwv542, bwv582 and
rach-prelude23-06, and others), and the pieces' own appearance code
causes many problems that no commit removes, in most of the 35 pieces;
30 commits that do not engrave do not say so.
