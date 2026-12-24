# mutopia: variants of the old-syntax commits of MutopiaProject#1190 (auto-beam fix round)

Session for the fix round of
<https://github.com/MutopiaProject/MutopiaProject/pull/1190>
(`treewide/auto-beam`), after the review in session
`mutopia/2026-12-22-review-1190a` (run 50973035750).

`mutopia-fix-1190a/branch.bundle` holds the rebuilt branch: the removal of
the auto-beam settings of each of the 70 pieces, the old-syntax commits
across pieces, the other old-syntax commits of each piece, then the 70
updates.  It had 182 commits on `treewide/guile` 3c14a6c82 at first; the
final branch has 181 commits (10b6d72f9) on `treewide/guile` 575dd1037.

The workflow `mutopia-fix-1190a.yml` engraves each piece that an
old-syntax commit other than its auto-beam removal changes, at each of its
states (`states.tsv`), with LilyPond 2.26.0 and the build of the branch,
and compares consecutive states (`compare-states.py`): make status,
warnings, PDF pages as pixels at 50 dpi, MIDI notes, notes struck again
while sounding or never released, and collisions on the pages that differ
(`scan.py`, `collide.py` from the review session).  When
`pairs.tsv` is present, it compares the pairs of states it lists instead.

`compare-states.py` extracts each zip of PDFs into a directory of its own.
Before run 51451682114 it extracted the A4 and the letter zip into one
directory, so that for a piece with several PDFs the letter files
replaced the A4 files and only the letter pages were compared and
scanned; the states of runs 51327528316 and 51423537965 were compared
again with the fixed script, outside CI.

A piece in `convert-first.txt` is converted before each of its old-syntax
states is engraved, with the hand edits that its update makes (`\cresc`
and `\dim` of the Chopin pieces, the tremolo code of Symphony 3, the
tagline of k478), because without them those states do not engrave.

Runs:

- 51327528316: the branch at 179 commits; chp-10-01, Chop-28-4a and k478
  failed to engrave in every state, as they were not converted first.
- 51423537965: the branch at 182 commits (8af76cdaa), with the pieces of
  `convert-first.txt` converted first.
- 51447574239: probes, each the final old-syntax state of a piece
  without one of its overrides or sets, compared with that state
  (`pairs.tsv`).
- 51451682114: the variants of french-suite-5 (the stroke styles of the
  grace notes, stem-end-position) and chp-10-01 (four fingering offsets
  of bar 32, the offset of legato in bar 1).
- 51456872287: the states of 5.Inquietude at the pushed head 1fc19ee73,
  where 41f023097 removes only the stray ) of dynShiftY instead of the
  whole function, which moved the ff of bar 50 onto a beam at
  10b6d72f9.
- 51495976733: the states of bwv855a on the restacked base 903231a3a:
  the update at the restacked head 0bf447093, and the new branch before
  and after bd5ed9fb2, which adds the e of the last chord of the left
  hand after BG 14 page 39, and after its update.

The workflow `mutopia-fix-1190a-strict.yml` merges the branch in
`mutopia-fix-1190a-strict/branch.bundle` into the current `strict-ci`, the
top of the stack, with the directories of the 70 pieces
(`mutopia-fix-1190a-strict/pieces.txt`) taken from the branch, checks that
the merge changes nothing else, and runs `make --keep-going check` for
those pieces with `LC_ALL=C`.

Strict runs:

- 51444677778: the branch at 182 commits; passed.
- 51451682127: the branch at 181 commits (10b6d72f9) merged into
  `strict-ci` f5149dc9d; `LC_ALL=C make --keep-going check` exited 0 and
  engraved the 70 pieces.
- 51456872430: the pushed head 1fc19ee73 merged into `strict-ci`
  f5149dc9d; `LC_ALL=C make --keep-going check` exited 0 and engraved
  the 70 pieces.
- 51496928403: the pushed head f484ddc82 merged into `strict-ci`
  547004955 (e792bf673, which changes only bwv855a.ly);
  `LC_ALL=C make --keep-going check` exited 0 and engraved the 70
  pieces.

The workflow `mutopia-fix-1190a-final.yml` engraves the branch in
`mutopia-fix-1190a-final/branch.bundle` as the review session did, in
three groups of pieces, plain and with page-number checks, scans the
pages for collisions in 8 shards, and compares the beams with the
published editions (run 49395557877) and the MIDI with run 49483542209
and with the review head e25b16750 (run 50973035750).

Final run: 51451682167, the branch at 181 commits (10b6d72f9).
The pushed head 1fc19ee73 differs from 10b6d72f9 only in 5.Inquietude
(run 51456872287).

The pushed head f484ddc82 has the 181 commits of 1fc19ee73 on the
restacked base 903231a3a and the new commit bd5ed9fb2 of bwv855a.
