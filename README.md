# mutopia: variants of the old-syntax commits of MutopiaProject#1190 (auto-beam fix round)

Session for the fix round of
<https://github.com/MutopiaProject/MutopiaProject/pull/1190>
(`treewide/auto-beam`), after the review in session
`mutopia/2026-12-22-review-1190a` (run 50973035750).

`mutopia-fix-1190a/branch.bundle` holds the rebuilt branch, 179 commits on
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

Runs: pending.
