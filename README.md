<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of treewide/pitch (MutopiaProject#1185) at 4b6cc8e8c, d1098ff2a, and 88119ad22, engraved with LilyPond 2.26.0 and compared with the published MIDI and with the branch before each review

The first review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
rebased `treewide/pitch` on master 37e804ce2 and removed the appearance
code that fails or makes LilyPond 2.26 compress pages: the font-shape
`roman` of GiordanoG/caromioben, the `forced-distance` of
BachJS/BWV639/Ich_ruf_zu_dir2, `ragged-bottom` in VivaldiA/O8/spring and
summer, and the `page-count = 1` of La Marche des Scythes in
RoyerJNP/PremierLivre (head 4b6cc8e8c).  The second added three commits
(head d1098ff2a): f32d1435b restores the dynamics that the defs.ly of
MozartWA/KV581/k581 defines as Scheme lists, and c55ca71ff and d1098ff2a
set `tempoWholesPerMinute` in the `\midiTempo` of HandelGF/HWV56/Messiah
and RoyerJNP/PremierLivre.  It also checked the bwv599 appearance code
and the do'' of La Majestueuse that the published MIDI has at quarter
171.  The third (head 88119ad22) splits the commits so that each does
one thing: the removals of appearance code, of settings LilyPond 2.26
lacks, and of beam settings, and the k581 restorations, are commits of
their own, and each `update to LilyPond 2.26` holds what the piece needs
to engrave with the same notes.  It keeps `ragged-bottom` in spring and
summer, folds c55ca71ff and d1098ff2a into the updates of Messiah and
PremierLivre, gives LullyJB/LWV61/LWV61Phaeton the same `\midiTempo`, and
writes the k581 dynamics before the update, so that the clarinet needs
no `\!`.  Its tree differs from that of d1098ff2a in four files: the
music-commands.ily of Phaeton, the clarinet-i.ly of k581, and the
spring-score.ly and summer-score.ly of VivaldiA/O8.  The session
`mutopia/2026-12-14-pitch` holds the earlier runs and the scripts, copied
here into `mutopia-review-1185/`.

## Files

- `mutopia-review-1185/ftp.diff`: `git diff --binary 37e804ce2 88119ad22
  -- ftp`, which each job applies to the tooling of `collection-pages` at
  a4f174ed9 (#1176).  Its 143 files have the same blobs at a4f174ed9 and
  at master 37e804ce2.  Earlier commits of the session hold the diff of
  the earlier heads, with 145 files; the tree of d1098ff2a is that of
  a388a5998, the commit named in the message of 30b16b2.
- `mutopia-review-1185/warnings.py`: compares the warning and error lines
  of the log of each piece with those of another run, with the temporary
  directories of the build removed from file names.
- `mutopia-review-1185/layout.py`: `compare` compares the staff positions
  on each page of the PDFs of two runs; `gaps` lists the gaps between the
  staves of each page and the pages with a gap below a natural gap,
  22.4 pt within a system of spring and summer.
- `mutopia-review-1185/bwv599-variants.py`: removes one kind of
  appearance code from bwv599.ly, or all of them.
- `mutopia-review-1185/velocities.py`: compares the notes and velocities
  of the MIDI files of a piece with those of another run.
- `mutopia-review-1185/grace/`: bars 26 and 27 of the right hand of La
  Majestueuse over a bass, with the appoggiatura of bar 27, with it
  after a run that ends on re'' instead of do'', and without it.
- The other files of `mutopia-review-1185/` are those of the session
  `mutopia/2026-12-14-pitch`.
- `.github/workflows/mutopia-review-1185.yml`: the jobs engrave, sceaux,
  and sceaux-parts of that session, which delete the dangling links of
  the pieces before engraving and compare with run 49753310407, the head
  d1098ff2a: the MIDI notes, the velocities of k581, the warnings of each
  piece, the staff positions on each page, and in the Sceaux editions the
  MIDI files byte for byte, the tempo warnings, and the page counts of
  the parts; the job ragged, which engraves spring and summer with and
  without `ragged-bottom` and measures their staff gaps; the job
  experiment, which runs only with `[experiment]` in the commit message;
  and the jobs variants, variants-midi, and grace, which run only with
  `[variants]`.

## Runners

ubuntu-latest, with Nix and LilyPond 2.26.0 from the flake of the tooling.

## Runs

- 49925482348 (6f93697, tree of 88119ad22): 27 of 27 pieces engrave with
  `make check-pieces check-glyphs`, which passes.  Their MIDI notes are
  those of run 49753310407, and 20 have the published notes, the other 7
  being the known differences.  k581 has 0 warnings, and its velocities
  are those of run 49753310407 in every MIDI file, without the `\!` of the
  clarinet.  The warnings of 24 pieces are those of run 49753310407,
  and BWV549prelude only loses a "Fontconfig error: No writable cache
  directories".  The staff positions are the same on every page of 80
  PDFs; only the scores of spring and summer differ, since run
  49753310407 engraved them without `ragged-bottom`, and engrave fails at
  this comparison.  spring now warns that A4 pages 12, 13, 21, and 23 are
  compressed (4 "ragged-bottom was specified, but page must be
  compressed"); summer warns for A4 pages 1 and 13 and letter pages 6
  (over-full by 1.6 staff-spaces), 12, and 15, in place of the over-full
  A4 page 13 (4.8) and letter page 1 (2.5) of run 49753310407.  sceaux
  engraves the 3 main files with status 0 and the MIDI notes of run
  49753310407, its 140 MIDI files are the same byte for byte, and the
  staff positions of the 3 scores are the same; it fails at the
  comparison with the published MIDI as in run 49753310407.  Its warnings
  are those of run 49753310407, except that Phaeton loses its
  "tempoWholesPerMinuteAsMoment is deprecated" (1 to 0).  sceaux-parts
  passes: the page counts and staff positions of its 22 scores are the
  same, and Phaeton loses its 8 tempo warnings.  In sceaux and
  sceaux-parts, the warnings.py of 6f93697 reports every warning of the
  Sceaux editions as changed, since it did not remove their temporary
  directories from file names; the warnings.py of the next commit does,
  and run locally on the logs of both runs it gives the results above.
  - ragged: pages with a staff gap below 22.4 pt.

    | Score | With `ragged-bottom` (warned) | Without (silent) |
    |---|---|---|
    | spring A4 | 12, 13, 21, 23 (24 pages) | 11, 12, 13, 20, 22, 23 (23 pages) |
    | spring letter | none (25 pages) | none (25 pages) |
    | summer A4 | 1, 13 (28 pages) | 1, 12, 13 (27 pages) |
    | summer letter | 6, 12, 15 (27 pages) | 1, 6, 12, 15 (27 pages) |

    Without `ragged-bottom`, LilyPond 2.26 warns only for the over-full
    A4 page 13 and letter page 1 of summer but compresses more pages, so
    `ragged-bottom` stays.
- 49753310407 (30b16b2, tree of d1098ff2a, `[variants]`): engrave passes;
  27 of 27 pieces engrave with `make check-pieces check-glyphs`, their
  MIDI notes are those of run 49709742707, and 20 have the published
  notes, the other 7 being the known differences.  k581 has 0 warnings
  in place of 76 "Ignoring non-music expression"; its MIDI files have the
  notes of run 49709742707, and only velocities change, from each
  restored dynamic on.  Each restored dynamic prints at its note in the
  score.  sceaux engraves the 3 main files with the MIDI notes of run
  49709742707, and its 140 MIDI files are the same byte for byte; it
  fails at the comparison with the published MIDI as in run 49709742707.
  The tempo warning "tempoWholesPerMinuteAsMoment is deprecated" is gone
  from Messiah and PremierLivre (before 1 in each main file, 13 in the
  Messiah parts, 1 in the PremierLivre letter score); Phaeton keeps 1 and
  8.  sceaux-parts passes.
  - variants: bwv599 has 32 warnings, 16 `\change Staff` in the MIDI
    score and 16 rest collisions at lines 121, 159, 167, and 173, with
    and without the extra-offset overrides, `\rshiftI`, the tie
    directions, the pitched rests, or `system-count = 3`.  Without the
    stem directions it has 40, without `\shiftOn` 42, and without all of
    these 86, the added ones being "this Voice needs a \voiceXx or
    \shiftXx setting".  variants-midi: every variant has the MIDI notes
    of the unchanged piece.
  - grace: with the appoggiatura, LilyPond reports "Going back in MIDI
    time", plays the appoggiatura at quarter 35/12 with the last note of
    the run, and plays bar 27 of the right hand 1/32 of a quarter late
    (sib' at 97/32, do'' at 177/32, re'' at 193/32), with the run ending
    on do'' or on re''; the bass strikes at 3 and 6.  Without it, there
    is no error and every note is on the beat.
- 49709742707 (1f42c1d, tree of 4b6cc8e8c): engrave passes; 27 of 27
  pieces engrave, their MIDI notes are those of run 49538839811, and 20
  have the published notes, the other 7 being the known differences.
  sceaux engraves the 3 main files with the MIDI notes of run 49538839811
  and fails at the comparison with the published MIDI, where Messiah and
  PremierLivre differ as the pull request describes.  sceaux-parts
  engraves the 21 parts and the letter score of PremierLivre, all with
  status 0, including the two keyboard parts of Messiah that failed at
  `\dpts` in run 49538839811.  La Marche des Scythes has 7 pages in A4
  and 6 in letter, without the "too few pages" and compression warnings of
  run 49707757819.
- 49709234919 (cfa021d, experiment): copies of summer without the
  overrides and `\noBreak` of summer-sonnet.ly, without the global staff
  size of summer-score.ly, and without both, each still have one
  over-full page; the unchanged copy has the two of run 49709742707.
- 49707757819 (679cf96, tree of 241abb633, without the PremierLivre
  change): the same results as 49709742707 except PremierLivre, whose La
  Marche des Scythes is compressed onto one page by 582.3 staff-spaces in
  A4 and 565.1 in letter.  The warnings of caromioben (448), Ich_ruf_zu_dir2
  (2), and spring (8) are gone; summer keeps 2 over-full pages.

## Outcome

The pull request was pushed at 4b6cc8e8c, at d1098ff2a, and at
88119ad22, each time with its description updated.  `ragged-bottom`
stays in spring and summer, and their compression warnings are listed in
the description.  No bwv599 appearance code causes a
warning, so it stays.  The warnings left are listed in the description
of the pull request.
