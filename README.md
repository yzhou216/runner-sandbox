<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of treewide/pitch (MutopiaProject#1185) at f0ef88e65, Messiah and Phaeton pieces engraved alone with LilyPond 2.26.0 with and without the Hara_kiri_engraver and Axis_group_engraver lines

Checks the claims of the update commits of HandelGF/HWV56/Messiah
(ce82b4a55) and LullyJB/LWV61/LWV61Phaeton (d63bc8d1d) of
<https://github.com/MutopiaProject/MutopiaProject/pull/1185> that LilyPond
2.26 crashes with the lines `(consists "Hara_kiri_engraver")` and
`(remove "Axis_group_engraver")` of the staff functions.

## Files

- `mutopia-review-1185-harakiri/variant.py`: puts the lines back into
  common/staff.ily (and, for Phaeton, the score files of
  CDAepaphusLibye): both (`both`), only the `Axis_group_engraver` line
  (`axis`), only the `Hara_kiri_engraver` line (`consists`), or none
  (`head`).
- `mutopia-review-1185-harakiri/test.sh`: converts the files with
  convert-ly as `mutopia/2026-12-17-review-1185` does and engraves
  CDairBass and BLchorus of Messiah, and CDAepaphusLibye and AABtroupe of
  Phaeton, each alone.
- `.github/workflows/mutopia-review-1185-harakiri.yml`: one job per
  edition and variant, with LilyPond 2.26.0 from the flake of the tooling
  of collection-pages at a4f174ed9.

## Runners

ubuntu-latest, with Nix.

## Runs

- 50191279072 (4bd2f28): with both lines or only the
  `Axis_group_engraver` line, Messiah CDairBass ends with status 139
  (segmentation fault) after 3 programming errors "At least one vertical
  axis group needs to be created in the first time step", and Phaeton
  AABtroupe with status 139 after 1; BLchorus and CDAepaphusLibye engrave
  with status 0, BLchorus with its empty staves kept and its top two
  staves overlapping on page 2.  With only the `Hara_kiri_engraver` line,
  every piece engraves with status 0 and the warnings "unknown
  translator" and "cannot find" for `Hara_kiri_engraver`.  As the branch
  has them (head), every piece engraves with status 0.

## Outcome

The crash claims of ce82b4a55 and d63bc8d1d hold; the
`Hara_kiri_engraver` line alone only warns.
