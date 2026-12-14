<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: engraving and MIDI of the 13 other-2 pieces with LilyPond 2.26

The 13 pieces of the `other-2` workstream
([mutopia-other-2/pieces.txt](mutopia-other-2/pieces.txt)) fail with
LilyPond 2.26.0 for unrelated reasons.  The fixes are on the branch
`treewide/other-2` of MutopiaProject/MutopiaProject, one commit for each of
12 pieces, draft pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1180>.
HaydnFJ/O76/op76-n1 is left out: the build takes its sed templates
`part_template.ly` and `score_template.ly` as entries, and the files of the
quartets are in `op76-n1-lys/1` to `op76-n1-lys/6`.

The workflow [mutopia-other-2.yml](.github/workflows/mutopia-other-2.yml)
checks out the tooling of collection-pages (#1176) at a4f174ed9 and
engraves the pieces in the shell of the flake with the `ftp/` files of
master or with the snapshot of the branch in `mutopia-other-2/ftp`, runs
`check-pieces` and `check-glyphs`, and compares the notes of each MIDI file
with the one that mutopiaproject.org publishes, with
[compare.sh](mutopia-other-2/compare.sh) and `midi-notes.py` (from
`mutopia/2026-12-14-midi-compare`).  The `experiments` job runs LilyPond on
the minimal inputs of [mutopia-other-2/exp](mutopia-other-2/exp).  Every
job ran on `ubuntu-latest`, three jobs a run.

## Runs

- 49283051981: master, an earlier state of the branch, and the first experiments,
  which showed that the `\pageBreak` at the start of a score crashes
  HWV370 and Erlkoenig_alt, and tried three variants of each piece.
- 49332291171: master and the branch at 7f1c06f58, and the minimal inputs
  below.  The run fails as a whole because every piece fails on master; the
  branch job, which fails only for a piece that `left-out.txt` does not
  list or for `check-glyphs`, passed.

| Files | Engraved | Same MIDI notes as published |
|---|---|---|
| master | 0 of 13 | no MIDI |
| 7f1c06f58 | 12 of 13 | 8 of 12 |

The four pieces whose MIDI differs:

- HandelGF/HWV370/hwv370: HWV370-score-1.mid has one more note, the c' of
  voice 1 on beat 2 of bar 5, while voice 2 holds the same c'.  LilyPond
  2.6, which made the published MIDI, did not strike it again.  The MIDI
  of the master files in run 49283051981 has the same note.
- MozartWA/KV594/Fantasia: the published MIDI, from LilyPond 2.6, lacks 28
  repeated pitches in and after the grace groups of bars 7, 63, 110, 125,
  and 135 to 138, and places the notes after each grace group 1/192 to
  5/128 of a quarter note early.
- RachmaninoffS/O23/rach-prelude23-05: three notes of bar 4 are d''
  instead of g', from the correction in 87b835d40, newer than the
  published files.
- SchubertF/D328/Erlkoenig_alt: each track has the same notes and the
  voice the same onsets.  The published MIDI plays each `\repeat tremolo`
  of the piano at twice its written speed, so its right hand ends at
  quarter note 349 and its left hand at 572, while the voice ends at 586.

MussorgskyM/pictures-at-an-exhibition: the tooling engraves only
`pictures-at-an-exhibition-all.ly`, so the 16 published MIDI files of
single movements have no counterpart; the 16 of the whole cycle have the
same notes.

## Upstream bug report, not filed

LilyPond 2.26.0 aborts when a score whose music begins with `\pageBreak`
follows a title or a top-level markup and needs more than one system.  It
is LilyPond issue 6175 <https://gitlab.com/lilypond/lilypond/-/issues/6175>,
closed by merge request 3210
<https://gitlab.com/lilypond/lilypond/-/merge_requests/3210> on
2026-11-03 for 2.27.5, which ignores such a break with a warning.  The
stable/2.26 branch has no backport.  A report would ask for one.

Input, `a-title-pagebreak-at-start.ly`:

```lilypond
\version "2.26.0"
\header { title = "T" }
{ \pageBreak \repeat unfold 18 c'1 }
```

Command:

```sh
lilypond a-title-pagebreak-at-start.ly
```

Output of GNU LilyPond 2.26.0 (running Guile 3.0), exit status 134:

```text
Processing `a-title-pagebreak-at-start.ly'
Parsing...
Interpreting music...[8][16]
Preprocessing graphical objects...
Finding the ideal number of pages...
Fitting music on 1 page...lilypond: page-breaking.cc:1125: void Page_breaking::line_divisions_rec(vsize, const Line_division&, const Line_division&, Line_division*): Assertion `my_index == 0' failed.
```

`\markup "T"` in place of the `\header` crashes the same way.  Without the
title, without the `\pageBreak`, with 17 notes, or with the `\pageBreak`
after the first note, LilyPond engraves the input.  LilyPond 2.27.5 and
2.27.6, run locally, engrave it on one page.

HWV370 and Erlkoenig_alt avoid the crash on the branch: HWV370 replaces
its page breaks at the start of movements with `breakbefore = ##t` in the
`\header` of the scores, and Erlkoenig_alt drops a `\pageBreak` at the start
of its only score.
