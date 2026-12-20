<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: seventh review of pull request 1181 (treewide/syntax), engraved at f7b56c11a with LilyPond 2.26.0

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the tooling of
collection-pages (#1176) at b792a972196f4825f174c47e59e4c0022a622bb4,
its head, of the head f7b56c11ab44c4f5e5cedd7f7393a9b8834bd614 of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>, for a
review of the pull request.  The workflow and the scripts under
`mutopia-review-1181g` come from the branch
mutopia/2026-12-19-fix-1181f; the workflow also downloads the build of
run 50568997456 and compares it with its own.

## Runs

- 50594416372 (63f0d7b): the 46 pieces at f7b56c11a, with no file
  replaced.  Every piece engraves, and `check-glyphs` and
  `check-pieces` pass.  Every MIDI file is identical to that of
  2a01ead38 and has the notes of cea390b27.  Every one of the 230
  files of the build is identical to that of run 50568997456, which
  used the tooling at ee7e93cc0.  The warnings are those of 50568997456.
