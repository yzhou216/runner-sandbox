# mutopia/2026-12-24-fix-1188

Tests for MutopiaProject PR 1188
<https://github.com/MutopiaProject/MutopiaProject/pull/1188>, branch
treewide/sceaux-2.26, with LilyPond 2.26.0.  The workflow is
.github/workflows/mutopia-fix-1188.yml; the jobs, patches, and scripts
are in mutopia-fix-1188/.  Unpushed commits reach the jobs through
series.bundle on base.txt.

## Runs

- 51619590307, on 5b709b271 (the series without the removal of the
  David minimal page breaker): head jobs, all variants, convert,
  published MIDI, check, optest.  Check passes (make --keep-going check
  0 on strict-ci 4c9734611 plus the branch); MIDI 52 of 52 (David) and
  96 of 105 (Hippolyte); the Hippolyte commits job was cancelled by the
  next push.
- 51622115038, on 8fe9c4f97 (trees of the pushed head 6731ebd57): hDs,
  hDp1, hDp2, vDms2, vDpts, vDmidi, vDup0, vDpart, vDpsp, convert,
  check, and commits for both pieces including the base.  All jobs
  succeeded; check 0; the convert job reproduces both updates (30 and
  151 files) with only the listed hand edits; each commit before an
  add-file commit fails check-pieces as the base does, and the add-file
  commits build.
