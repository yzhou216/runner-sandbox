<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject: engrave the pieces of open pull requests with LilyPond 2.26.0

`.github/workflows/mutopia-engrave-open-prs.yml` engraves, on
`ubuntu-latest`, the pieces that each open pull request of
<https://github.com/MutopiaProject/MutopiaProject> adds or changes.  It uses
`piece engrave` from the flake of pull request 1149, with one matrix job per
pull request, and uploads the engraved files and the LilyPond log.  The
matrix pins each pull request's head and its merge base with `master`.

Runs, one per audit round:

| Round | Run | Pull requests |
|---|---|---|
| 1 | 49199481908 | all open |
| 2 | 49400406588, 49447375354 | fixed after round 1 |
| 3 | 49605880411, 49607678901 | 21 fixed after round 2 |
| 4 | 49804308398 | 13 fixed after round 3 |

In each round, the jobs for 1091 (BrahmsJ/O102) and 1140 (OziE) fail
because the piece list also names subdirectories without an entry file
("no file to engrave").  The pieces themselves engrave; 1091 keeps 40
"MIDI channel wrapped around" warnings from its own source.
