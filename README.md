<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys) review: engraving per commit with LilyPond 2.26.0

Engraves MozartWA/KV299/Mozart-Concerto, ElgarE/there-is-sweet-music,
WadeJF/adeste, and the control BachJS/BWV776/bach-invention-05 at master
d3de81b29 and at each of 81ae0a181, 41ae3c15d, b8cb8e8c6, and 3e610b4e9,
A4 and letter, on ubuntu-latest, and compares the published files.  Also
runs the head's build-aux/ on master's pieces, and the head on scratch
pieces for the new mutopiacomposer check.

Run 51663261169 (ubuntu-latest, LilyPond 2.26.0 of the flake), success:

- master and all four commits: the three pieces and the control engrave
  with status ok; warnings 44 (Mozart-Concerto), 0, 0, 4 (control) at
  every commit.  PDFs (A4 and letter), MIDI files, and previews are
  identical by content at every commit.  The only change in published
  files is Elgar-A2.ly in there-is-sweet-music-lys.zip at 41ae3c15d
  (header block gone).  Metadata identical apart from that source size.
- mixed (master pieces, head build-aux): the three pieces fail with
  "catalog/composers.scm has no such key" for the five values; control ok.
- edge (head, scratch pieces): known #"KEY" without composer fails on the
  published-source rule; unknown key fails before LilyPond, with and
  without composer, one message; known #"KEY" with composer, keys in
  comments, and a key straight after a closing quote pass; a Guile
  failure on catalog/composers.scm exits 1 and writes no metadata.
