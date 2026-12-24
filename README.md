<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fix of MutopiaProject pull request 1183 (treewide/entries) with LilyPond 2.26.0

Rebuilt series of <https://github.com/MutopiaProject/MutopiaProject/pull/1183>,
16 commits on treewide/pitch at 1b772e632, engraved from
mutopia-fix-1183/series.bundle (head 2ec7583c1).  After the runs only the
messages changed; the series was pushed as 7006bb9f9 with the same trees.
The workflow is .github/workflows/mutopia-fix-1183.yml; scripts and
patches come from the branch mutopia/2026-12-24-review-1183.

## Runs

- 51615599966: fmt (nix fmt at each commit and lint-commits, clean),
  identical (k130 PDFs and MIDI files of the \LowerText commit and its
  parent, the same byte for byte), and strict (make --keep-going check
  with LC_ALL=C for the four pieces on the series with the rest of
  strict-ci rebased onto it: passes).  Its plan job failed on a path, so
  it engraved nothing.
- 51618044304: every state and the variants k130-nocresc, k130-cresc,
  k130-origcresc, op76n1-deprecated, and op76n1-nocresc.

## Outcome

- Every head engraves; MIDI notes match the published files (k130 44 of
  44, vivaldi-o3 180 of 180, hallelujah 5 of 5, op76 20 of 20 each).
- Trio extra-offset removal: 2 contacts removed, none added.  op76-n5
  \slurDown removal: 10 removed, none added.  vivaldi figures s2.*2: 8
  removed, none added, MIDI unchanged.  k130-origcresc against k130-cresc:
  1 removed, none added, onsets and pitches kept.  Restored bass and
  viola crescendos: no contact added, velocities only.
- analysis/group.py writes the contact list of the pull request
  description from the classified head reports.
