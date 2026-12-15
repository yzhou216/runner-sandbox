<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the Sceaux editions of Lully engraved with LilyPond 2.26.0

Engraves LullyJB/LWV05/lwv05, LullyJB/LWV08/lwv08,
LullyJB/LWV22/LWV22LesPlaisirsDeLIleEnchantee and LullyJB/LWV56/lwv56 of
<https://github.com/MutopiaProject/MutopiaProject> for
<https://github.com/MutopiaProject/MutopiaProject/pull/1191>.

`.github/workflows/mutopia-sceaux-lully.yml` runs one job per piece on
`ubuntu-latest`.  Each job checks out the tooling of `collection-pages` at
57c1372de, puts the piece from the snapshot in `mutopia-sceaux-lully/ftp`
in place, runs `make check-pieces check-glyphs` in `nix develop`, and
compares the note events of each MIDI file with the published one with
`mutopia-sceaux-lully/compare-midi.sh` and `midi-notes.py`.  The logs,
the built files and the output go in the artifacts `evidence-0` to
`evidence-3`.

| Run | Snapshot | Outcome |
|---|---|---|
| 49446743081 | da9e7ec54 | failure: LWV05 and LWV08 found no score file, and the LWV56 parts rejected the string value of `-dpart` |
| 49482736580 | 06c430b4c | success: every MIDI file matches except `lwv08-2.mid`, which lacks the missing quinte part |
| 49484286990 | 5131d819e | success: all 194 MIDI files match the published notes |
| 49485840902 | fcc6b2723 | success: 194 of 194, the baseline before the engraving cleanup |
| 49488163723 | aac72b598 | success: 194 MIDI files identical to the baseline; the incipits piled up above the systems |
| 49533860466 | 3c1d6374a | success: 194 of 194; the first page of LWV08 over-full by 127.5 staff spaces |
| 49535216459 | e8a14071a | success, replaced by the next run before inspection |
| 49537049681 | 20fb755b1 | success: 194 MIDI files identical to the baseline and to the published notes, A4 and letter paper right; the tree of the pull request head 81c30818e |

Run IDs are under <https://github.com/yzhou216/runner-sandbox/actions/runs/>.
