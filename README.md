<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: engraving and MIDI of the 46 unfold-repeats pieces with LilyPond 2.26

The 46 pieces of the `unfold-repeats` workstream
(`mutopia/lists/unfold-repeats.tsv` of
<https://github.com/yzhou216/runner-sandbox/tree/mutopia/2026-12-14-fix-plan>)
fail with LilyPond 2.26.0 on "In procedure unfold-repeats: Wrong number of
arguments".  The fixes are on the branch `treewide/unfold-repeats` of
MutopiaProject/MutopiaProject, draft pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1178>:

| Commit | Change | Patch |
|---|---|---|
| 7004a5d94 | `\applyMusic #unfold-repeats` to `\unfoldRepeats` in 44 pieces | `unfold` |
| 8ab441054 | convert-ly to 2.26.0 of the two files that define `unfoldTremolos` in MozartWA/KV447/MozartHornConcerto3 and MozartWA/KV495/MozartHornConcerto4 | `convert` |
| 1c2f1b14b | `(unfold-repeats mus)` to `(unfold-repeats '() mus)` there | `mozart` |
| ac2f29f08 | `\deprecatedcresc` to `<>\cresc` in DiabelliA/O149/op149-6 | `head` |

[mutopia-unfold-repeats/patches](mutopia-unfold-repeats/patches) holds the
diff of `ftp/` from master to each commit.  The workflow
[mutopia-unfold-repeats.yml](.github/workflows/mutopia-unfold-repeats.yml)
checks out the tooling of collection-pages (#1176) at a4f174ed9, applies a
patch, checks that convert-ly, as the build runs it, keeps every added line,
engraves the pieces with `make check-pieces check-glyphs` in the shell of the
flake, and compares the notes of the MIDI files with those that
mutopiaproject.org publishes, with `compare-midi.sh` and `midi-notes.py`
(from `mutopia/2026-12-14-midi-compare`).  `midi-classify.py` sorts the
notes that only one MIDI file has into duplicate unisons and notes that the
other file holds.  Every job ran on `ubuntu-latest`.

## Runs

- 49280987644: master and `unfold`, and the `convert` job, which ran
  `convert-ly --edit --to=2.26.0` on the two Mozart files and uploaded the
  diff that became 8ab441054.
- 49282305797: `convert`, `mozart`, and `head`, with the A4 pages of
  op149-6 rendered beside the published ones.
- 49328147238: `head` again, and `merge-unisons`, an experiment that sets
  `midiMergeUnisons` in the MIDI scores of the two horn concertos with
  `merge-unisons.sh`.

Each run fails as a whole because some pieces fail or differ in MIDI at that
commit; the numbers are:

| Files | Engraved | Same MIDI notes as published |
|---|---|---|
| master | 0 of 46 | no MIDI |
| unfold | 43 of 46 | 43 of 46 |
| convert | 43 of 46 | 43 of 46 |
| mozart | 45 of 46 | 43 of 46 |
| head | 46 of 46 | 44 of 46 |

At head, `check-pieces` and `check-glyphs` pass for the 46 pieces.

## MIDI of the two horn concertos

LilyPond 2.13.9 (KV447) and 2.13.10 (KV495) made the published MIDI files.
Every note that only one file has is at the onset and pitch of a note that
the other plays or holds:

- LilyPond 2.13 merged a note into a sounding note of the same pitch in the
  same track (`Midi_walker::do_start_note`); 2.26 merges only notes that
  start together unless `midiMergeUnisons` is set.  This gives 194 notes
  only in the new MIDI of each piece, most in the staff of all the strings.
  With `midiMergeUnisons` (run 49328147238, `merge-unisons`), 9 remain for
  KV447 and 3 for KV495: grace notes of the solo horn and string notes whose
  overlap with a held note changed.
- LilyPond 2.13.9 struck tied notes again; 2.13.10 rewrote
  `tie-performer.cc`.  This gives the 183 notes only in the published MIDI
  of KV447, each the second note of a tie in the same staff.
