<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of treewide/pitch (MutopiaProject#1185) at 4b6cc8e8c and d1098ff2a, engraved with LilyPond 2.26.0 and compared with the published MIDI and with the branch before each review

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
171.  The session `mutopia/2026-12-14-pitch` holds the earlier runs and
the scripts, copied here into `mutopia-review-1185/`.

## Files

- `mutopia-review-1185/ftp.diff`: `git diff --binary 37e804ce2 HEAD --
  ftp` of the reviewed branch, which each job applies to the tooling of
  `collection-pages` at a4f174ed9 (#1176).  Its 145 files have the same
  blobs at a4f174ed9 and at master 37e804ce2.  The tree of d1098ff2a is
  that of a388a5998, the commit named in the message of 30b16b2.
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
  and sceaux-parts of that session, comparing with run 49709742707, the
  head 4b6cc8e8c; the velocities of k581, the warning counts of k581 and
  bwv599, and the byte comparison and tempo warnings of the Sceaux
  editions; the job experiment, which runs only with `[experiment]` in
  the commit message; and the jobs variants, variants-midi, and grace,
  which run only with `[variants]`.

## Runners

ubuntu-latest, with Nix and LilyPond 2.26.0 from the flake of the tooling.

## Runs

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

The pull request was pushed at 4b6cc8e8c and then at d1098ff2a, each
time with its description updated.  No bwv599 appearance code causes a
warning, so it stays.  The warnings left are listed in the description
of the pull request.
