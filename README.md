<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: DavidEtJonathas and HippolyteEtAricie ported to LilyPond 2.26.0 without layout code that fails, engraved, and compared with the earlier and the published MIDI

The branch `treewide/sceaux-2.26` of MutopiaProject/MutopiaProject
(<https://github.com/MutopiaProject/MutopiaProject/pull/1188>, on #1183)
ports the editions by Nicolas Sceaux of CharpentierMA/H490/DavidEtJonathas
and RameauJP/HippolyteEtAricie to LilyPond 2.26.0.  Under the Engraving
chapter of the manual (#1174), its head 3fede5ec0 removes the layout code
of the library that fails in LilyPond 2.26 instead of porting it.

## Files

- `sceaux-other/ftp/`: the directories of the two pieces at 3fede5ec0,
  which each job copies over the tooling of `collection-pages` at 57c1372de
  (#1176).
- `sceaux-other/midi-notes.py`, `sceaux-other/compare-midi.sh`: compare
  the notes (onset and pitch) of each MIDI file with the file of the same
  name in another directory, and fail on any difference.
- `.github/workflows/mutopia-sceaux-other.yml`: one job per piece, which
  runs `make --keep-going PIECES_UNDER=<piece> check-pieces check-glyphs`
  in the development shell, compares the MIDI files with those of run
  49482908881 and, for information, with the published ones, and uploads
  the logs and outputs as `evidence-<name>`.

## Runners

`ubuntu-latest` for both jobs.

## Outcome

Run 49445630984 (4706c8c) engraved the branch at 475cfec02.  Both pieces
engraved; the MIDI comparison with the published files failed for both.
It showed the HippolyteEtAricie duet DBBhippolyteAricie missing (case of
the directory name), instrument names and incipits piled up above the
first system, every DavidEtJonathas part engraving the full score
(`-dpart` is a string in 2.26), the title page repeated before each act
of DavidEtJonathas, and the deprecated `tempoWholesPerMinuteAsMoment`.

Run 49482908881 (146e08c) engraved the branch at 9970aefdd, which had
the beam settings of BBAentree translated to `beamExceptions`,
`page-top-space` translated to `top-system-spacing`, the incipits placed
by hand, and the volta numbers written with `\volta-number`.  Both
pieces engraved with `check-pieces` and `check-glyphs`; DavidEtJonathas
had the same notes as the published MIDI in 52 of 52 files and
HippolyteEtAricie in 96 of 105.

Run 49486975455 (8ea4269b) engraved the head of the pull request,
3fede5ec0, which removes that code and the layout settings that fail in
LilyPond 2.26.  Both jobs succeeded:

- DavidEtJonathas: the score and 7 parts in A4 and letter,
  `check-pieces` and `check-glyphs` pass, and 52 of 52 MIDI files have the
  same notes as in run 49482908881 and as the published ones.
- HippolyteEtAricie: the score in A4 and letter, `check-pieces` and
  `check-glyphs` pass, and 105 of 105 MIDI files have the same notes as in
  run 49482908881.  96 of 105 have the same notes as the published ones.
  In 5 files the new MIDI has one more note, a pitch already sounding in
  the same staff.  In CGBthesee (54), ECAdiane (88), EEBaricieHippolyte
  (91), and EFIariette (103), LilyPond 2.26 plays 1 or 2 grace notes that
  LilyPond 2.11 did not play, reports "Going back in MIDI time", and plays
  the rest of the voice later by 1/32 to 77/192 of a quarter note.

The LilyPond messages are the same in the last two runs.  The pull
request lists them.

The pull request now has one commit per piece, b6d47fc34 and 012f45701,
in which each file changes once.  The tree of 012f45701 is the tree of
3fede5ec0, which run 49486975455 engraved.
