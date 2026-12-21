<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of pull request 1181 (treewide/syntax) at d02faf200, engraved with LilyPond 2.26.0 and the build of master

Engraving, on `ubuntu-latest` with LilyPond 2.26.0 and the build of
master that the head is based on, of
<https://github.com/MutopiaProject/MutopiaProject/pull/1181> at
d02faf2009929ded6b13c8e64e8f67b72ccd3195, for review.  The variants
change `ChopinFF/O25/PS-chopin-25-02/PS-chopin-25-02-lys/a4-PS-chopin-25-02-i.ly`
or `ChopinFF/O10/chopin-op-10-09-wfi/chopin-op-10-09-wfi.ly` with
`mutopia-review-1181j/variant.sh`.  Each job compares its files with
those of run 50722382011, the engraving that the pull request cites.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/50759309885>:
  head, a4i-nb17, and a4i-nd45, all successful.  The files of head are
  the same byte for byte as those of run 50722382011.  In a4i-nb17,
  which deletes the `\break` before bar 17 of a4-PS-chopin-25-02-i.ly,
  only the archive of sources differs: the PDFs are the same.  In
  a4i-nd45, which deletes the call `#(Dynamik 0 2.4 #t)` before the p of
  bar 45, the p prints 4.4 points from the beam instead of 6.5.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/50865503969>:
  wfi-19, successful.  With `#(set-global-staff-size 19)`,
  LilyPond compresses page 3 of the A4 score by 0.2 staff spaces and
  page 2 of the letter score by 5.0, and "più" of bar 23 ends 6.7 points
  past the staff in the A4 score and within it in the letter score; at
  head, it ends 20.1 and 11.9 points past, measured by the ink of the
  glyphs.  The MIDI file is the same as at head.
