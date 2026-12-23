<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: pull request 1182 with LilyPond 2.26.0, the fixes of its fourth review and of the collisions that the code of its pieces causes, one change per variant, and the branch engraved with master and with treewide/syntax, and checked on strict-ci

Pull request 1182
<https://github.com/MutopiaProject/MutopiaProject/pull/1182>, branch
`treewide/other-1` of MutopiaProject/MutopiaProject, fixes the engraving
of 14 pieces with LilyPond 2.26.0.  `.github/workflows/mutopia-fix-1182e.yml`
runs on `ubuntu-latest` with Nix from `cachix/install-nix-action`: it
checks out MutopiaProject at `TOOLING`, puts the files of the pieces in
place from the snapshot in `mutopia-fix-1182e/ftp/`, deletes dangling
symbolic links, runs `mutopia-fix-1182e/variants/VARIANT.sh`, and runs
`make check-pieces check-glyphs` in `nix develop`.  A `lilypond` wrapper
writes the arguments of each run to the log of the piece.
`mutopia-fix-1182e/compare-midi.sh` compares the notes of each MIDI file
with the one that mutopiaproject.org publishes.  The compare job compares
each variant with its base, as `mutopia-fix-1182e/variants/pairs.txt`
lists them, with `mutopia-fix-1182e/compare-builds.sh`: the warnings, the
note events of each MIDI file, and the pages of each PDF rendered at
50 dpi.  The base `prev` is the `evidence-final` artifact of `PREV_RUN`.

The variant `master` puts back the files of the pieces as `TOOLING` has
them; `final` engraves the snapshot as it is.  `mutopia-fix-1182e/old/ftp/`
holds ArtDeToucherLeClavecin in the syntax of LilyPond 2.11, as the commit
that removes its InstrumentName `space-alist` leaves it (46976da6d on the
branch at c4e8ea3c9), the base of the variants c0 to c5.

The snapshot is that of commit 14d9f53, from the branch at d9cdbbd88,
64 commits on `treewide/syntax` at 5e76624e4: the 60 of 754ee819c and
four new ones, two in BWV1041, one in ArtDeToucherLeClavecin, and one
in Sym9, with the update commits of ArtDeToucherLeClavecin and Sym9
converted again.  The branch was pushed as 82a511fae, the same commits
with the same tree and their final messages, part of stack 1224
<https://github.com/MutopiaProject/MutopiaProject/stack/1224>.  The
variants b1, bv, cv, and sv each put back the change of one of the new
commits.  The job `strict` checks out MutopiaProject at `STRICT`, the
branch strict-ci, puts the files of the 14 pieces in place, and runs
`make --keep-going check PIECES_UNDER="$PIECES" LC_ALL=C`.

The snapshot of commit ba81c98, which run 50973078751 engraved, was
that of the branch at a3fce1f11, 60 commits on `treewide/syntax` at
a53098858, pushed as 82d1d892d and restacked as 754ee819c, whose 14
piece directories are the same.  Its variants m7 and m9 put back, one
at a time, the two Stem length overrides of minuit_chretiens that two
commits of that piece change.

## Runs

| Run | Files | Outcome |
|---|---|---|
| 50760244735 | snapshot at 0e9674ad3 (e0), and the variants emf, eua, ept, ehf, ef0 to ef2, ec1 to ec3, es, es7, and es9, with the tooling of master at ced93cfb1 | all engrave; emf, eua, ept, and ehf, each with a removed setting put back, give the same pages and MIDI note events; ef1 (`^\f`) and ec1 (the cresc. on the upper staff) clear the collisions of bars 16 and 23 of minuit_chretiens |
| 50805696189 | snapshot at 1e96eacf1 (final), and eq | final failed for lack of `variants/final.sh`; eq engraved |
| 50806734658 | snapshot at 1e96eacf1 (final), and eq, compared with the build of 8f67cd663 in run 50272097324 of `mutopia/2026-12-16-review-1182` | 14 of 14 engraved, check-glyphs passes; 60 of 61 MIDI files with the same note events, 112 of 114 PDF files with the same pages, the others those of minuit_chretiens |
| 50919561873 | master at ced93cfb1, and 29 variants: ms1, bpa, bab, bns, bnp, bpb, bpd, bpe, bpe1, bpf, bpg, bsl, bfp, ch1, sv3, c0 to c5, bsu, chA, chE, chF, chH, chI, chK, chS | master 13 of 14 fail, a failure; each fix changes only the pages of its collision, with the same MIDI note events and warnings but for line numbers; bsu, c4, c5, and the ch shapes trade one collision for another or add a command |
| 50926462396 | snapshot at d1c1719d3 (final), and master at ced93cfb1, compared with run 50806734658 | final 14 of 14 engraved, check-glyphs passes, no "compressing over-full page"; 64 of 64 MIDI files with the same note events, 102 of 114 PDF files with the same pages, the others those of the fixed collisions; master 13 of 14 fail, a failure |
| 50967461793 | the snapshot of e9f8345, the files of c4e8ea3c9, with the build of `treewide/syntax` at a53098858 (final), and the pieces as a53098858 has them (master), compared with run 50926462396 | final 14 of 14 engraved, check-pieces and check-glyphs pass; 64 of 64 MIDI files with the same note events, 114 of 114 PDF files with the same pages, and the same warnings; master 13 of 14 fail, a failure, and lvb_sonate_111_1 the same as in final |
| 50973078751 | snapshot at a3fce1f11 (final), compared with run 50967461793; m7, minuit_chretiens without the Stem length override at line 207 alone, compared with that build; m9, minuit_chretiens as at a3fce1f11, compared with m7; master as before | final 14 of 14 engraved, check-pieces and check-glyphs pass; 64 of 64 MIDI files with the same note events; 110 of 114 PDF files with the same pages, the others page 3 of minuit_chretiens and page 23 of ArtDeToucherLeClavecin in both paper sizes; the warnings the same but for the 4 Stem.length deprecations of minuit_chretiens; m7 changes page 3 of minuit_chretiens and removes 2 of them, the lyric extender of bar 25 0.24 points from the beam on A4 page 3; m9 changes no page and removes the other 2; master 13 of 14 fail, a failure |
| 51387554793 | snapshot at d9cdbbd88 (final), compared with run 50973078751; b1, bv, cv, and sv, each compared with final; master at 5e76624e4; strict, `make --keep-going check` on strict-ci at f5149dc9d with the 14 pieces of d9cdbbd88 | final 14 of 14 engraved, check-pieces and check-glyphs pass; 64 of 64 MIDI files with the same note events; 80 of 114 PDF files with the same pages, the others the 34 part files of Sym9; the warnings the same but for the 8 of BWV1041 and the 2 of ArtDeToucherLeClavecin that the new commits remove, and the Fontconfig line of Bach-Duet3 in run 50973078751; b1, bv, and cv the same pages and MIDI note events with 4, 4, and 2 more warnings; sv the same MIDI note events and warnings, 22 of 56 PDF files of Sym9 with the same pages, its parts 196 A4 and 210 Letter pages in place of 214 and 226; strict passes, with the same warnings as final; master 13 of 14 fail, a failure |

The failure of a run is that of its master job, which engraves the
pieces without the fixes of the branch.
