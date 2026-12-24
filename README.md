<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: variants, collision scan, final build, and strict check of the tenth revision of pull request 1181, with LilyPond 2.26.0

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of each
state, of variants of the old head e5db2bfbf of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>
(treewide/syntax), and the final build of the 44 pieces of the pull
request at e5db2bfbf and at the new series on eee2d24bb.  The new commits
come in through the bundles of `mutopia-fix-1181-r10f/` and
`mutopia-fix-1181-r10g/`.

## Variants

Each variant of `mutopia-fix-1181-r10/states.txt` and `states-1.txt`
engraves the pieces it names at the commit it names, with the files under
`mutopia-fix-1181-r10/variants/VARIANT/ftp` in place of those of the
build.  Variants ending in `c` add `colors.ly`, a colour for each kind
of curve, fingering, string number, and tuplet number.

- head, head44, headc: e5db2bfbf as it is.
- S24, S24g, S24gw: PS-chopin-25-02 after the update, with and without
  the avoid-slur override of bar 67.
- bmh-u, bmh-uv, bmh-b, bmh-b-v, bmh-84, bmh-84-v: EmmettDD/bmh with and
  without `\dynamicUp` and `\dynamicNeutral` around the cross-staff pp.
- d706-r, d706-f, d706-rf, d706-fp, d706-pc: SchubertF-D706-Psalm23
  without the RESTEXO of bar 20 and the DYNEXO calls tried for bar 83.
- tantum-c, tantum-pc: SchubertF-D962-TantumErgo without the DYNEXO
  calls behind contacts.
- op-hs: chopin-op-10-09-wfi without the `\hspace #9.5` of bar 23.
- mye5: the five updates without the minimum-Y-extent override.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51518254698>:
  head, the S24 variants, the bmh-b and bmh-84 variants, the d706 and
  tantum-pc variants, op-hs, and mye5.  Success.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51521854670>:
  tantum-c, d706-rf, bmh-u, bmh-uv, head44, and headc.  Success.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51530506365>
  (`mutopia-fix-1181-r10f/`): the 44 pieces at e5db2bfbf (old) and at
  a134418ee (new, and newc with `colors.ly`); compare; `nix fmt` at each
  commit and on the tree, and lint-commits, on eee2d24bb..a134418ee; and
  `make --keep-going check LC_ALL=C` on 86de4e273, strict-ci at
  547004955 with the change of e5db2bfbf..a134418ee.  Success: MIDI
  files the same byte for byte, only the 19 files of the changes differ,
  lint and `nix fmt` clean, and the strict check passes with no failed
  piece and no missing glyph.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51532563019>
  (`mutopia-fix-1181-r10g/`): lint-commits on eee2d24bb..beae94469,
  the tree of a134418ee with two messages changed.  Success.

## Outcome

beae94469 was pushed to treewide/syntax on eee2d24bb.  The collision
list of its description comes from the PDFs of newc, scanned with
`mutopia-fix-1181-r10-tools/scan2.py contacts` and classified with
`coll.py` and `collmd.py`.  `ink_base.py` picks, for each text span, the
subset of a font embedded twice whose glyph names match its characters.
`scan2.py diff` and `diffmax.py` show that each glyph and path of the 166
PDFs of newc lies within 0.1 points of that of new.
