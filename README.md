<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: engraving and MIDI of the 43 syntax pieces and 3 SousaJP marches with LilyPond 2.26

The 43 pieces of the `syntax` workstream (`mutopia/lists/syntax.tsv` of
<https://github.com/yzhou216/runner-sandbox/tree/mutopia/2026-12-14-fix-plan>)
fail with LilyPond 2.26.0 on a syntax error, and SousaJP/TheGladiator,
TheInvincibleEagle, and TheLibertyBell fail `make check-glyphs` on U+0095
in their taglines.  The fixes are the 32 commits of the branch
`treewide/syntax` of MutopiaProject/MutopiaProject, draft pull request
<https://github.com/MutopiaProject/MutopiaProject/pull/1181>, head
cea390b27.  Each file changes in one commit.  They follow
doc/engraving.texi (#1174) and add no appearance code apart from the output
of convert-ly on code the pieces already had.

[mutopia-syntax/list.txt](mutopia-syntax/list.txt) holds the 46 pieces, and
[mutopia-syntax/patches](mutopia-syntax/patches) the commits as
`git format-patch origin/master..HEAD`.  The workflow
[mutopia-syntax.yml](.github/workflows/mutopia-syntax.yml) runs a matrix
over `before` (master) and `after` (master with the patches applied).  Each
job checks out the tooling of collection-pages (#1176) at a4f174ed9,
downloads the published MIDI files with `fetch-published.sh`, engraves the
pieces with `make check-pieces check-glyphs` in the shell of the flake, and
compares the notes of the MIDI files with the published ones by onset and
pitch with `compare.py` and `midi-notes.py`.  Every job ran on
`ubuntu-latest`.

## Runs

- 49328068770: the first 12 commits.  SardainL/complainte and
  ChopinFF/O25/PS-chopin-25-02 failed on `\deprecatedcresc`, which
  convert-ly writes for `\cresc`.
- 49390311257: 14 commits, with the fixes of those two pieces.  The CC
  BY-SA taglines of five pieces ran past the edge of the page.
- 49391155707: 14 commits, with those taglines in three lines.
- 49393345235: 15 commits, with 4a36b41db, which formats the changed files
  with `nix fmt` for the treefmt check of the pull request.  Its results
  and MIDI reports are the same as those of 49391155707.
- 49487172474: the 16 commits rewritten after the engraving policy, head
  7958103c2.  Its results and MIDI reports against the published files are
  the same as those of 49393345235, and the note events of all 144 MIDI
  files of the `after` job are the same as in 49393345235 by
  `midi-notes.py`.  The only new warnings are two over-full pages of
  PS-chopin-25-02, compressed.

The 32 commits of cea390b27 regroup those 16 by piece, so that each file
changes in one commit.  Their tree is the same as that of 7958103c2, and
they were not engraved again.

Each run fails as a whole because the `after` job fails at the MIDI step,
where 19 pieces differ; its engraving step succeeds.  The numbers of
49487172474 are:

| Files | Engraved | All glyphs | Same MIDI notes as published |
|---|---|---|---|
| before | 3 of 46 | 0 of 3 | 1 of 3 |
| after | 46 of 46 | 46 of 46 | 27 of 46 |

## MIDI differences

None comes from the commits:

- Two voices of a staff play the same pitch at the same time or one right
  after the other.  The old MIDI files have one note there, and 2.26 two:
  Austria, Lyngham, eugenia, CRson, HSpre5, MWfan, Psalm23, complainte,
  TheLibertyBell, PS-chopin-25-02, and 30 notes of TantumErgo, whose MIDI
  score puts both violins and the viola on one staff.
- TantumErgo, bar 33: the 2.11 MIDI plays the tied E-flat of violin I from
  beat 3 and leaves out the A-flat of violin II.
- Onsets after grace notes and tuplets differ by up to 18/384 of a quarter
  note, with the same notes in the same order: bmh, sor_op2_2, sor_op2_3,
  TheInvincibleEagle, TheLibertyBell, and PS-chopin-25-02.  The two Sousa
  marches differ the same way in the `before` job.
- partita-1: the published MIDI files are of 2013, before 967d4c045 (#1118)
  changed bar 6 of the Sarabande from B to A.
- k477: `\partCombine` keeps the C of oboe II in the last bar of the score in
  2.4, and the E of oboe I in 2.26.
- Thaxted: the chord name `c/e` under `\transpose c' bes` is voiced D3,
  B-flat3, F4 in 2.4 and D3, F3, B-flat3 in 2.26.
- DieNacht: the 2.11 MIDI writes dynamics as channel volume at velocity 127.
  In 2.26, the `\ppppp` a sixteenth before the note after a fermata gives
  that note velocity 0 in the two bass voices, 8 notes, and 1 in the tenors.
