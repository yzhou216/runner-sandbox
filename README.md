# MutopiaProject #1189 review (1189b-c): variants of ClementiM/O42/clementi-op42 at da32ec27d

Variants of the head da32ec27d of MutopiaProject/MutopiaProject#1189
(`treewide/guile`), each a patch on the Clementi piece that removes one kind
of appearance code from one file, engraved with the build of the branch,
LilyPond 2.26.0, A4 and letter, in the C locale, with point-and-click links,
and measured with the scripts of the main review run 51565479945 (branch
`mutopia/2026-12-24-review-1189b`, state `clementiop42-9` is the head).

The workflow is `.github/workflows/mutopia-review-1189b-c-var.yml`; the
patches are in `mutopia-review-1189b-c/variants/`.

## Runs

- 51569862600: cancelled (patch paths wrong).
- 51570749757: 28 variants, `mutopia-review-1189b-c/variants-run1.json`.
- 51574861943: 16 variants, `mutopia-review-1189b-c/variants-run2.json`.
- 51577604283: 3 variants, `mutopia-review-1189b-c/variants.json`.

## Variants

- `c-vspace`: remove the `vspace` markup command of `ilys/book-titling.ily`.
- `c-pNN-xo`, `c-LNN-xo`: remove every `extra-offset` override and revert of
  one file.
- `c-pNN-sp`: remove the `" "` strings before and after the inline scores of
  one file.
- `c-pNN-nb`: remove every `\noBreak` of one file.
- `c-p08-prop`: remove `\setProportionalScore` of p1-08.
- `c-p09-shape`: remove `\shapeSlur` of p1-09.
- `c-p12-nh`: remove the NoteHead, Stem, and Flag stencil overrides of the
  chord example of p1-12.
- `c-L41c-barnum`: restore the default Bar_number_engraver of lesson 41
  (Corelli).
- `c-LNN-cp`: remove the control-points overrides of one file.
- `c-LNN-pos`: remove the Beam positions overrides of one file.
- `c-LNN-al`: remove `\right-align`, `\left-align`, and `\halign #CENTER`
  from the markups of one file.
- `c-LNN-ic`, `c-LNN-so`, `c-LNN-stem`: remove `\ignoreClashNote(Once)`,
  `\shiftOff`, or `\stemUp`, `\stemDown`, and `\stemNeutral` of one file.

`mutopia-review-1189b-c/mkpatch.py` writes the patches from the repository
at da32ec27d, and `mutopia-review-1189b-c/cmp.py` compares a variant report
with the head report, matching contacts by paper, kind pair, and the source
location of the nearest note head, with line numbers mapped through the
patch.
