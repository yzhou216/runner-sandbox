<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of MutopiaProject#1201 (paper size settings), margins of 15 pieces engraved before, after, and with the settings the removed calls reset deleted

Engraving on `ubuntu-latest` with the build of #1172 and LilyPond 2.26.0
of the 15 pieces of `mutopia-review-1201/pieces.txt`, from
`mutopia-paper-size/tree` of the session `mutopia/2026-12-16-paper-size`
(master at f0ea24846 with the open fix pull requests merged):

- `old`: the tree as it is.
- `new`: with `mutopia-paper-size/patches/0001-paper-size.patch`, the
  changes of `treewide/paper-size` at 1b869fd2a.
- `fix`: with `mutopia-review-1201/patches/0002-reset-settings.patch` as
  well, which deletes 29 `top-margin`, `bottom-margin`, `indent`, and
  `line-width` settings that a removed `set-default-paper-size` or
  `set-paper-size` came after, and the two `system-count = #5` of
  `BachJS/BWV36b/bwv0036b/bwv0036b-lys/bwv0036b_continuo.ly`.

LilyPond 2.26 `set-paper-dimensions` (`scm/lily/paper.scm`) removes
`line-width` and redefines `top-margin`, `bottom-margin`, `indent`,
`short-indent`, and `binding-offset`, so these settings had no effect on
master and take effect once the call goes.

`mutopia-review-1201/margins.sh` gives, for each piece and paper size, the
smallest distance between the content and each edge of the page, the
pages whose content touches an edge, and the layout warnings.

## Run

[49985479514](https://github.com/yzhou216/runner-sandbox/actions/runs/49985479514):
all 15 pieces engrave in the three trees.

- `new`: top margins of 1.7 mm (BWV609/Lobt, BWV646/Womut), 2.0 mm
  (Brandenburg1-2, also 2.0 mm at the bottom; Mendelssohn_op65_6),
  2.6 mm (BWV625/ChristlagMut), 4.0 mm (BWV549prelude), 5.0 mm (bwv599),
  5.2 mm (BuxWV 208, 209), bottom margins of 5.5 mm (Reger) and 6.0 mm
  (Schumann romanze), against 10 mm in `old`.  The instrument names of
  BachJS/BWV1087/14-canons-bwv-1087 are cut off at the left edge of 20 A4
  and 11 letter pages (`indent = 0.0`, `line-width = 18.0\cm`).
  bwv0036b: "cannot find line breaking" 2 to 4, the last system of the
  recitative runs off the right edge of A4.
- `fix`: every top and bottom margin is 10 mm or more, no page of BWV1087
  is cut off, and bwv0036b has 1 failed line breaking and 9 cut pages,
  against 2 and 10 in `old`.  The 4 compressed pages of BWV1087 stay; they
  come from its `\pageBreak` after each canon on letter.
- `mutopia review-1201` run 49984934536 failed: the pieces were removed
  before the patch was applied.
