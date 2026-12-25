<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject#1183 at d5b5f6480: head engraved and measured with LilyPond 2.26.0, with variants

Session `mutopia-review-1183j`, branch `mutopia/2026-12-25-review-1183j`,
review of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>
(`treewide/entries`, d5b5f6480, on `treewide/pitch` 1b772e632), head in
depth.  Pieces: MozartWA/KV130/k130, HandelGF/hallelujah, HaydnFJ/O76/op76-n1
to op76-n6, and VivaldiA/O3/vivaldi-o3.

The workflow `.github/workflows/mutopia-review-1183j.yml` engraves each state
of `mutopia-review-1183j/states.json` (a piece at a commit, with an optional
patch) on `ubuntu-latest` with the repository's own build (`nix develop`,
LilyPond 2.26.0), A4 and letter, point-and-click on.  `measure.py` measures
ink contacts, gaps between staves and systems, staves, pages, and MIDI notes;
`links.py` and `annot2.py` give each contact the source of its objects.  The
compare job compares each variant with its parent, the head MIDI files and
page counts with those of mutopiaproject.org (`midicmp.py`, `pubpages.py`),
and renders the crops of `probe.txt` (`probe.py`).  States with `from_run`
take the PDFs (and, unless `remeasure`, the reports) of an earlier run.
Scripts `geom.py`, `measure.py`, `links.py`, `compare.py`, and `render.py`
come from `mutopia/2026-12-25-review-1182f`.

## Runs

- 51747248181: the 9 heads engraved; Measure failed because the pymupdf of
  nixpkgs-unstable was not in the binary cache and its build failed.
  Cancelled; `PYENV` is now pinned to nixpkgs 9166c1c5.
- 51748239486: the 9 heads, engraved and measured; all succeeded.  MIDI
  pitches and onsets match the published files in every file; warnings as
  the description lists them.
- 51751444419: the heads measured again (curves sampled with 96 segments,
  flags on note heads counted) and 7 variants: n2-pcresc (the `_` of
  `iii-viola.ily:69`, no change in any page), n3-es39 (no contact at
  `iv-violin1.ily:39` at the head), k130-v2beams, k130-f1b25, and k130-f1b75
  (the contacts stay, or go only with respacing), n1-bang, and n6-bang (no
  change in any page).
- 51754858667: probes of every page with ink past the right end of the
  staves, and n1-bang2, which removes only the "!" of `iv-viola.ily:141` and
  the last of `iv-violin1.ily:142` of op76-n1: the two naturals are no longer
  printed and the 8 natural-on-slur contacts they made are gone (crops 028 to
  033 of the `out` artifact).
- 51756157498: variants k130-sord, n1-arco, and n2-stacc, which write `-`
  for the `^` of the texts on bar lines ("con sordino" and "senza sord." of
  k130, the three "arco" of op76-n1, the three "sempre stacc." of op76-n2).
  k130: no contact changes.  op76-n1: only the contact of the cello "arco"
  (`iv-violoncello.ily:234`, letter score page 15) goes.  op76-n2: only the 4
  contacts of the cello "sempre stacc." (`iii-violoncello.ily:68`, score page
  10 in each paper size) go.  No variant adds a contact.
- 51757135834: n2-vc, without only the `^` of `iii-violoncello.ily:68` of
  op76-n2, at the head and at 359954d20, where op76-n2 first engraves: in
  both, the 4 contacts go, none is added, and only page 10 of the score and
  page 4 of `violoncello.pdf` change, in each paper size.

## Outcome

All engravings succeeded with LilyPond 2.26.0.  At the head, the warnings,
compressed pages (474), ink past the paper (39 vivaldi-o3 pages), and contact
counts by kind match the description; MIDI pitches and onsets match the
published files.  Problems found: the two "!" of op76-n1 that the
description says print without "!" force naturals that touch slurs
(n1-bang2); the `^` of `iii-violoncello.ily:68` of op76-n2 puts its text on
bar lines (n2-vc); and 29 pages with ink past the right end of the staves
from LilyPond's default line breaking are not in the description.
