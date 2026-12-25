<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1183 at b11a5b681, each commit and its parent engraved with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>,
branch `treewide/entries`, range 1b772e632..b11a5b681 (21 commits on
`treewide/pitch`).  Pieces: MozartWA/KV130/k130, HandelGF/hallelujah,
HaydnFJ/O76/op76-n1 to op76-n6, and VivaldiA/O3/vivaldi-o3.

Files are in `mutopia-review-1183h/`:

- `states.json`: 19 jobs, each a list of states `LABEL SHA PIECE PATCH`.
- `engrave-states.sh`: checks out each state, applies
  `patches/PATCH.diff` when given, runs
  `make --keep-going PIECES_UNDER=PIECE pieces` on ubuntu-24.04 with
  point-and-click on, and measures the result.
- `measure.py`, `geom.py`, `links.py`, `annot.py`: page gaps, ink contacts
  from the PDF vector geometry, point-and-click links, and MIDI notes.
- `fmtcheck.sh`: `nix fmt` check at each commit.
- `patches/`: variants k130-nocresc, k130-cresc, k130-keepdefs,
  op76n1-deprecated, op76n1-nocresc.

## Runs

- 51723335127
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51723335127>:
  engrave matrix, all 19 jobs complete.  Its fmt job failed because it ran
  `nix build .#lint-commits`, which is an app, not a package.
- 51723673419
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51723673419>:
  `nix run .#lint-commits` on the range and on each commit, and `nix fmt`
  at each commit.  Success.

## Outcome

- lint-commits passes on the range and on each of the 21 commits, and
  `nix fmt` changes nothing at any commit.
- Every engrave, contact, page, and MIDI claim of the commit messages
  holds, except ba3edf121 (HaydnFJ/O76/op76-n5: remove the \slurDown of
  the violins): at its parent, violin2.pdf page 5 in each paper size also
  has a natural touching the \slurDown slur of iv-violin2.ily:64, so there
  are 6 contacts per paper size, not 5, and that one stays after the
  commit with the slur above the natural.
