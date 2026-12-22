<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: final build of pull request 1181 at ba3463f0e with its own build and LilyPond 2.26.0, compared with run 50722382011

Engraving, on `ubuntu-latest` with LilyPond 2.26.0, of the 46 pieces of
the earlier records of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181> (its 44
pieces and the two songs of MozartWA/KV349) by
ba3463f0e4e2951c20a19f58b822ad6b9a846df3, the head of the pull request on
157aa73e4 (#1180), with its own build.  The workflow and the scripts come
from mutopia/2026-12-20-fix-1181i, without the snapshot: the job engraves
the pieces of the checkout.

## Runs

- 51041988964 (6115ba7): every piece engraves, `check-glyphs` and
  `check-pieces` pass, every MIDI file is identical to that of 2a01ead38
  and has the notes of cea390b27, the comparison with the published MIDI
  files is that of run 50722382011, and each of the 230 files of the
  build is the same byte for byte as in run 50722382011 (d02faf200 with
  the build of master at ced93cfb1).  The status and the warnings of
  each piece are those of run 50722382011, apart from the paths of the
  temporary directories in the warnings of BachJS/BWV1002/partita-1.
