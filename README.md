<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1181 at 5e76624e4, measuring the states its commit messages cite and four variants of PS-chopin-25-02, with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1181>
at 5e76624e413bb736e55ad7410323996fb3db466e.  The job `measure` measures
the PDFs of runs 50972623114 and 50972714314, the variants that the
commit messages cite, and compares the final build of run 51041988964
with run 50722382011.  `mutopia-review-1181k/ink.py` measures the minimum
distance between the glyph outlines of the embedded fonts and the vector
paths of a PDF, in points.

## Variants

Engraved with LilyPond 2.26.0 and the build of the head:

- k1: the head with `#(Text 0 2.6 #t)` before "poco a poco cresc." of
  bar 36 in letter-chopin-25-02-wfp.ly, as before 46870c2a6.
- k2: S11 of run 50972623114 with that call kept.
- k3: S13 of run 50972623114 with the overrides of DynamicTextSpanner
  before and after "smorz." kept in a4-PS-chopin-25-02-i.ly and the one
  after it in a4-chopin-25-02-wfp.ly, as before 4bd449f3d.
- k4: the head with those overrides.

## Runs
