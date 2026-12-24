<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1218 (catalog-keys) at fa407b2bc: engravings of the three header fixes and edge cases of the mutopiacomposer check, LilyPond 2.26.0

- Run 51529795413 (`mutopia review 1218`): `engrave` runs make
  check-pieces for MozartWA/KV299/Mozart-Concerto, ElgarE/there-is-sweet-music
  and WadeJF/adeste at each fix commit and its parent, and for the three with
  BachJS/BWV776/bach-invention-05 at the head; `compare` finds every PDF
  (A4 and letter) and MIDI byte-identical for each pair; only the source
  archive of the Elgar piece changes (Elgar-A2.ly loses its header).  `edge`
  runs engrave-piece.sh on scratch pieces at the head and its parent on
  ubuntu-latest and macos-latest: a key in a `%{ %}` block comment fails the
  piece at the head; `#"KEY"`, a key after a string with `%`, and the first
  of two keys on one line are not checked.
- Run 51530693428 (`mutopia review 1218 elgar`): the footer of Elgar-A2.pdf
  reads "Mojca Božič" both before and after 72a97a14c.
- Run 51530693167 was a duplicate, cancelled.
