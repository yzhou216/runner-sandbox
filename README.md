<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1181 at 5e76624e4, measuring the states its commit messages cite and six variants of PS-chopin-25-02, with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1181>
at 5e76624e413bb736e55ad7410323996fb3db466e.  The job `measure` measures
the PDFs of runs 50972623114 and 50972714314, the variants that the
commit messages cite, and of the variants below, and run 51339515590
compares the final build of run 51041988964 with run 50722382011.
`mutopia-review-1181k/ink.py` measures the minimum distance between the
glyph outlines of the embedded fonts and the vector paths of a PDF, in
points.

## Variants

Engraved with LilyPond 2.26.0 and the build of the head:

- k1: the head with `#(Text 0 2.6 #t)` before "poco a poco cresc." of
  bar 36 in letter-chopin-25-02-wfp.ly, as before 46870c2a6.
- k2: S11 of run 50972623114 with that call kept.
- k3: S13 of run 50972623114 with the overrides of DynamicTextSpanner
  before and after "smorz." kept in a4-PS-chopin-25-02-i.ly and the one
  after it in a4-chopin-25-02-wfp.ly, as before 4bd449f3d.
- k4: the head with those overrides.
- k5: S16 of run 50972623114, the state at ef68062ef, with the call of
  k1 kept in letter-chopin-25-02-wfp.ly.
- k6: the head with the `\break` before bar 17 of
  letter-PS-chopin-25-02-i.ly that ebfc638ca removes.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51339515590>
  engraved k1 to k4 and measured them with the states of runs
  50972623114 and 50972714314.  The final build of run 51041988964 is
  the same as that of run 50722382011 file for file, with the same
  status, and the same warnings but for temporary paths.  Its distances
  to curves are up to about 0.25 points too large: `ink.py` then
  flattened each Bezier curve into 12 chords.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51343368298>
  measured the same PDFs again with chords of at most 0.2 points, which
  give the figures of the commit messages, for example 0.03 and 0.01
  points for the "a tempo" of bar 58 at S11, and listed the contacts
  between adjacent systems.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51346156444>
  engraved k5 and k6 and listed the objects within 0.25 points of each
  curve in S07, S08, S09, and x9a to x9c.

Outcome: in k1 and k5, "poco a poco cresc." of bar 36 touches a natural
and a staff line of letter-chopin-25-02-wfp.ly, and in k2, S11 with the
call, it prints 1.75 points from a staff line.  In k3 and k4, "smorz."
prints 0.10 points from a staff line in a4-PS-chopin-25-02-i.ly and
"dim." of bar 66 0.36 and 0.42 points from a slur in k3 and 0.30 and
0.79 points in k4; nothing touches.  k6 compresses pages 1, 3, and 4 of
letter-PS-chopin-25-02-i.ly by 8.0, 14.1, and 9.1 staff spaces, where
the head compresses none.
