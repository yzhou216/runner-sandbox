# mutopia: variants of the old-syntax commits of MutopiaProject#1190 (auto-beam fix round)

Session for the fix round of
<https://github.com/MutopiaProject/MutopiaProject/pull/1190>
(`treewide/auto-beam`), after the review in session
`mutopia/2026-12-22-review-1190a` (run 50973035750).

`mutopia-fix-1190a/branch.bundle` holds the rebuilt branch, 182 commits on
`treewide/guile` 3c14a6c82: the removal of the auto-beam settings of each
of the 70 pieces, the old-syntax commits across pieces, the other
old-syntax commits of each piece, then the 70 updates.

The workflow `mutopia-fix-1190a.yml` engraves each piece that an
old-syntax commit other than its auto-beam removal changes, at each of its
states (`states.tsv`), with LilyPond 2.26.0 and the build of the branch,
and compares consecutive states (`compare-states.py`): make status,
warnings, PDF pages as pixels at 50 dpi, MIDI notes, notes struck again
while sounding or never released, and collisions on the pages that differ
(`scan.py`, `collide.py` from the review session).

A piece in `convert-first.txt` is converted before each of its old-syntax
states is engraved, with the hand edits that its update makes (`\cresc`
and `\dim` of the Chopin pieces, the tremolo code of Symphony 3, the
tagline of k478), because without them those states do not engrave.

Runs:

- 51327528316: the branch at 179 commits; chp-10-01, Chop-28-4a and k478
  failed to engrave in every state, as they were not converted first.
- 51423537965: the branch at 182 commits (8af76cdaa), with the pieces of
  `convert-first.txt` converted first.

The workflow `mutopia-fix-1190a-strict.yml` merges the branch in
`mutopia-fix-1190a-strict/branch.bundle` into the current `strict-ci`, the
top of the stack, with the directories of the 70 pieces
(`mutopia-fix-1190a-strict/pieces.txt`) taken from the branch, checks that
the merge changes nothing else, and runs `make --keep-going check` for
those pieces with `LC_ALL=C`.

Strict runs: pending.
