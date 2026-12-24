# Head variants of group b of MutopiaProject pull request 1189 at da32ec27d

Variants of the head da32ec27d of MutopiaProject pull request 1189
(`treewide/guile`) for the pieces bwv0036b, bwv847a, bwv848b, bwv849b,
bwv853b, and LVB_Sonate_02no1_2, engraved with the build of the head and
LilyPond 2.26.0, A4 and letter, in the C locale, by the workflow
`mutopia review 1189b-b variants`.  Each variant is a patch under
`mutopia-review-1189b-b/variants/` that removes one kind of appearance
code, so that contacts and warnings can be compared with the head states
of run 51565479945 on branch `mutopia/2026-12-24-review-1189b`.

Runs:

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51570558321>:
  first batch, 26 variants (b36-ver of this run failed, as its patch
  wrote a vertical tab instead of a backslash).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51574216492>:
  second batch, 10 variants, with b36-ver corrected.

The variant workflow applies each patch from the root of the sandbox
checkout (`../sandbox/$PATCH`).
