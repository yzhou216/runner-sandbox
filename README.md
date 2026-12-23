<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: final build of treewide/pitch (MutopiaProject#1185) on treewide/other-1, with pedal-mark sides, Sceaux variants, minimal files, CI's pieces job, make check of its strict-ci merge in the C locale, and the Sceaux editions at the restacked head

Final build of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
after the fixes of the seventh review round, engraved with LilyPond
2.26.0 and the build of its base, `treewide/other-1`
(<https://github.com/MutopiaProject/MutopiaProject/pull/1182>) at
82d1d892d, and compared with run 50921538818 of
`mutopia/2026-12-20-fix-1185f`, the final build of the head before,
0aa92e5fc.  The pull request is part of stack 1224; its head was
fff5c9d08, 79 commits on 82d1d892d.  After the restack of the stack
onto master 2b38c6427 and the move of the three commits of
<https://github.com/MutopiaProject/MutopiaProject/pull/1183> that add a
file for each score of the Sceaux editions, the head is df1bf4753, 82
commits on 754ee819c.  All jobs run on `ubuntu-latest`.

## Files

- `.github/workflows/mutopia-fix-1185g.yml`: the final build; its
  header describes each job.  A commit message with `[partial]` runs
  only the jobs it names in brackets.
- `.github/workflows/mutopia-fix-1185g-pedal.yml` and
  `mutopia-fix-1185g/pedal/pedal.ly`: each of `\rtoe`, `\ltoe`,
  `\rheel`, and `\lheel` with `_`, `^`, `-`, and no direction, in
  LilyPond 2.10.0, 2.10.33, 2.12.0, 2.12.3, and 2.26.0.
- `mutopia-fix-1185g/series.bundle`: the commits of the branch on
  82d1d892d (head `refs/heads/final-1185h`, fff5c9d08).
- `mutopia-fix-1185g/ftp.diff`: the changes of the branch under ftp/.
- `mutopia-fix-1185g/entries.diff`: the files that
  <https://github.com/MutopiaProject/MutopiaProject/pull/1183> adds for
  the three editions of Nicolas Sceaux, from `treewide/entries` at
  626a358fd.
- `mutopia-fix-1185g/variants.txt` and `mutopia-fix-1185g/variants/`:
  the organ pieces without the commit that writes each pedal mark for
  its foot (`-dir`), and Lobt without its `\textLengthOn` (`-notl`).
- `mutopia-fix-1185g/sx-variants/`: the editions and
  Valvasensi_Concerti with what one commit removes restored:
  `messiah-pt`, `phaeton-pt` (page-turn breaking), `messiah-nulls`,
  `phaeton-bar` (`\bar ""`), `upcase`, and `valv-upcase`
  (`string-upper-case`).
- `mutopia-fix-1185g/minimal/`: page-turn breaking with top-level
  markups (`mk`, `mk-nonb`, `mk-opt`, `pt`) and `\bar ""` or
  `\bar "|"` inside a half note (`bar-empty`, `bar-thin`).
- `mutopia-fix-1185g/ped.py`, `pedsides.py`, `pedpair.py`: the side of
  each toe and heel mark against the published PDFs.
- `mutopia-fix-1185g/reproduce.sh`: makes each update commit again from
  its parent.
- `mutopia-fix-1185g/sxcompare.py`: compares the variants of the
  editions with the entries job.
- `.github/workflows/mutopia-fix-1185g-ci3.yml`,
  `mutopia-fix-1185g/series-i.bundle` (head `refs/heads/final-1185i`,
  df1bf4753, on 754ee819c), and `mutopia-fix-1185g/ci3.py`: the pieces
  job of CI for the three editions at the new head with `LC_ALL=C`, the
  same build of the tree of 51268440687, and the comparison of their PDF
  and MIDI files.
- The other scripts and lists are those of
  `mutopia/2026-12-20-fix-1185f`.

## Runs

- 50967350020 (2017f13), pedal workflow: success.  LilyPond 2.10 and
  2.12 print a mark with `_` below and one with `^` above the staff;
  2.26.0 prints `\rtoe` and `\rheel` above and `\ltoe` and `\lheel`
  below whatever the direction.
- 51100433343 (15d6845): a draft of the series on the previous base.
  Every job passes but sceaux-parts, at its comparison of the parts with
  50921538818; the pieces job of CI showed a `make-regexp` error of
  Valvasensi_Concerti in the C locale.
- 51165507981 (b98b987): the series rebased on `treewide/other-1` at
  82d1d892d; cancelled by the next push.
- 51167926267 (a4f28f0): the series with optimal breaking kept for the
  parts of LWV61Phaeton, draft commit messages.  ci-pieces and
  reproduce fail at fetching the head from `series.bundle` under an old
  ref name, which 70f44f7 reads from the bundle; sceaux-parts fails as
  below; the other jobs pass.
- 51268294523 (866679f): every job skipped, since the commit message
  held `[partial]`.
- 51268440687 (70f44f7): the final build of fff5c9d08, tree 23b82c411.
  Every job passes but sceaux-parts, at its comparison of the staff
  positions of the parts with 50921538818: the 11 A4 parts of Messiah
  take 338 pages in place of 360 and the 7 of Phaeton 261 in place of
  275, as in 51167926267.  The 73 MIDI files of the pieces and the 148
  of the editions are those of 50921538818 byte for byte; the 1172 toe
  and heel marks print on the side of the published PDFs; the 30 update
  commits reproduce; the strict-ci merge (tree b471af579) passes
  `make --keep-going check` of the 30 pieces with `LC_ALL=C`, with no
  `make-regexp` error.
- 51326579431 (dc78bfc), ci3 workflow: at df1bf4753,
  `LC_ALL=C nix run .#piece -- build` of Messiah, LWV61Phaeton, and
  PremierLivre exits 0 with no `make-regexp` error, and `--changed
  754ee819c` builds all 30 pieces.  Against the same build of
  fff5c9d08 with entries.diff, the files of the three pieces have the
  same Git trees, the 148 MIDI files and the warnings are the same,
  and the 24 PDF files differ only in the /ID of the trailer.  Against
  the entries job of 51268440687, the MIDI files are the same byte for
  byte and the PDF files have the same pages, staff positions, text, and
  rendering at 36 dpi, with point-and-click links; compare fails only
  where ci3.py named the published PremierLivre-a4.pdf apart from
  PremierLivre.pdf.
- 51330961682 (d157204): the same with that name fixed; every job
  passes.
