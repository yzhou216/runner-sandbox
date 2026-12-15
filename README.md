<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: the 30 pieces of the pitch workstream (q, old-relative, ly:make-moment), fixed, engraved with LilyPond 2.26.0, and compared with the published MIDI

The 30 pieces of `mutopia/lists/pitch.tsv` of
`mutopia/2026-12-14-fix-plan` fail to engrave on master with the build of
LilyPond 2.26.0: 11 refer to a variable named `q`, 11 set
`#(ly:set-option 'old-relative)`, which convert-ly refuses, and on 8
convert-ly crashes in rule 2.25.3.  The branch `treewide/pitch` of
MutopiaProject/MutopiaProject
(<https://github.com/MutopiaProject/MutopiaProject/pull/1185>) fixes them
and the later errors of the same pieces in 30 commits, one per piece, at
2f23f60f6.  It follows doc/engraving.texi (#1174): code that only sets
the appearance of the page and fails in LilyPond 2.26 is removed, and
the Sceaux editions follow #1188 at 3fede5ec0.

## Files

- `mutopia-pitch/ftp.diff`: `git diff --binary origin/master HEAD -- ftp`
  of `treewide/pitch`, which each job applies to the tooling of
  `collection-pages` at a4f174ed9 (#1176).
- `pieces.txt`, `sceaux.txt`: the 27 pieces that the build finds and the 3
  editions of Nicolas Sceaux that it does not (HandelGF/HWV56/Messiah,
  LullyJB/LWV61/LWV61Phaeton, RoyerJNP/PremierLivre).
- `engrave-sceaux.sh`, `sceaux-main.txt`: engrave the main file of each
  edition as its own Makefile does, after convert-ly as the build runs it.
  `engrave-sceaux-parts.sh`, `sceaux-parts.txt`: the same for the parts
  that the `scores` files of #1183 list, and for the main file of
  PremierLivre with `-dpaper-size=letter`.
- `download-midi.sh`, `compare.py`, `midi-notes.py`: fetch the published
  MIDI files and compare the notes (onset and pitch) of each file with the
  new ones; `known-differences.txt` lists the pieces whose differences are
  explained below.
- `old-relative.ly`, `old-relative.txt`, `old-relative-lines.txt`,
  `octave.diff`: emulation of old-relative.  The job takes the octave marks
  of `octave.diff` back and includes `old-relative.ly` in place of each
  option line of master; it redefines `\relative` so that `<< >>` returns
  the reference pitch of its first element, the only effect of the option
  left in LilyPond 2.4 to 2.16, and logs each place where this gives
  another reference.
- `convert-ly-crash/`: the two inputs of the report below.

## Runners

`ubuntu-latest` for every job.

## Outcome

Runs 49282178072, 49389869467, 49392050473, 49393414645, and 49396100815
engraved earlier states of the fixes, each with fixes for the errors that
the run before showed: in the pieces first, then in the common library of
the Sceaux editions (Guile errors, `\lyricsto`, `car` of `'()`, and the
crash without `Axis_group_engraver`).  Run 49398335427 engraved 7f235ab45
with the first three jobs, and run 49443528232 the Sceaux parts at the same
head, all 21 with status 0.  The two commits after it write the volta
numbers of the Sceaux editions with `\volta-number`.

Run 49445411392 engraved f56f6befe, the head of the pull request before
the removal of appearance code (0d8f6f132 only adds whitespace), with all
four jobs:

- 27 of 27 pieces engrave with `make check-pieces check-glyphs`; on master
  0 of the 30 engrave (`pitch.tsv`).  20 of 27 have the same MIDI notes as
  the published files.  In BachJS/BWV549/BWV549prelude, BachJS/BWV599/bwv599,
  BachJS/BWV625/ChristlagMut, Mendelssohn-BartholdyF/O65/Mendelssohn_op65_6,
  MozartWA/KV581/k581, and VivaldiA/O8/summer, each note only in the new
  MIDI is a pitch already sounding in the same track of the published MIDI,
  for which LilyPond 2.4 to 2.12 wrote no new note-on.  In
  TownerDB/TrustAndObey, the chord name `f8/a` at quarter 60 is
  voiced 57 65 72 by LilyPond 2.4 and 57 60 65 by 2.26.
- The emulation of old-relative with the octave marks of master gives the
  same MIDI notes as the fixed pieces: the 14 octave marks of `octave.diff`
  (caromioben 9, spring 3, k581 2) keep the published pitches.  The option
  changes the reference at 18 places in caromioben, 3 in spring, 12 in
  k581 (2 of them change a pitch), and 1 in HSpre13 (at the end of a voice,
  no effect); at none in the 7 other pieces.
- The 3 Sceaux editions engrave from their main files, and the 21 parts
  that the `scores` files of #1183 list, all with status 0.
  LWV61Phaeton has the same notes as the 70 published MIDI files.  In
  Messiah, 50 of 56 files differ: the 1088 notes only in the published MIDI
  are all continuations of tied notes, which the published MIDI strikes
  again and LilyPond 2.26 holds, and the 4 notes only in the new MIDI are
  pitches already sounding.  In PremierLivre, 8 of 14 files differ: 97
  notes only in the published MIDI are tie continuations, 238 are notes of
  ornament runs and grace notes that the new MIDI has within a quarter note,
  and each note only in the new MIDI is one of these runs at its new time
  or a pitch already sounding.  The build tooling does not find these
  editions (#1183 adds their `scores` files).

Run 49533378336 engraved 7b1ca6ad7, the branch with the appearance code
removed: 27 of 27 pieces engrave with `make check-pieces check-glyphs`,
and the 27 pieces and the 3 Sceaux main files have the same MIDI notes
as run 49445411392.  Its 21 parts all reported that the part was not
defined for the opus and engraved the full score, since `-dpart` is a
string in LilyPond 2.26.

Run 49538839811 engraved the tree of 2f23f60f6 without the `\dpts` fix
of Messiah, with the Sceaux editions aligned with #1188:

- 27 of 27 pieces engrave with `make check-pieces check-glyphs`, and the
  3 Sceaux main files with status 0.  The 27 pieces and the 3 main files
  have the same MIDI notes as run 49445411392, and the comparison with
  the published MIDI gives the results above.
- LWV61Phaeton prints its title page on page 1 only; run 49533378336
  repeated it on pages 5, 7, 36, 61, 86, 107, and 139.
- With `-dpart` read as a symbol, the parts engrave their own music, and
  the keyboard and vocal-keyboard parts of Messiah stop at `\dpts` in
  BBairAlto: "Wrong type argument in position 1 (expecting Music):
  #<unspecified>".  `music-map` of LilyPond 2.26 applies
  `recompute-music-length` to the value of its function, and the function
  of `\dpts` returned that of `set!`.

Run 49540234660 engraved the parts with the tree of 2f23f60f6, in which
the function of `\dpts` returns the music: the 21 parts and the letter
score of PremierLivre engrave with status 0, the parts have 4 to 243
pages, and PremierLivre-let.pdf has pages of 612 x 792 pts
(`logs/pages.txt`).

## convert-ly crash in rule 2.25.3 (report for LilyPond, not filed)

`convert-ly` of LilyPond 2.26.0 stops with `ValueError: negative shift
count` on two forms of `ly:make-moment`, even in a comment, because
`make_moment_re` matches anywhere in the file.

Input `three-whole-notes.ly`:

```lilypond
\version "2.24.0"
{ \set Score.measureLength = #(ly:make-moment 3/1) c'1 }
```

Input `zero-second-argument.ly`:

```lilypond
\version "2.24.0"
% #(ly:make-moment 1 0)
{ c'1 }
```

Command: `convert-ly --to=2.26.0 FILE`.  Traceback of the first, from
`python/convertrules.py` of 2.26.0:

```
Applying conversion: 2.25.0, 2.25.1, 2.25.2, 2.25.3, Traceback (most recent call last):
  ...
  File ".../python/convertrules.py", line 4840, in conv
    s = re.sub(make_moment_re, make_moment_to_music_length, s)
  ...
  File ".../python/convertrules.py", line 4830, in make_moment_to_music_length
    return f'\\musicLength {(1 << (dlog - 1))}.'
ValueError: negative shift count
```

The second stops at line 4826, `if (1 << dlog) == d:`.  In
`make_moment_to_music_length`, `dlog = d.bit_length() - 1`: for `3/1`,
`dlog` is 0 and the branch for `n == 3` shifts by -1; for a denominator of
0, `dlog` is -1.  `3/1` could become `\musicLength \breve.`, and a
denominator of 0 could be left unchanged.  The pieces work around it with
`(ly:make-moment 6 2)`, which converts to `#6/2`, and by removing the
commented line.
