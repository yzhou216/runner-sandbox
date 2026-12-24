<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: second fresh review of pull request 1181 (treewide/syntax) at beae94469, each commit and its parent engraved with LilyPond 2.26.0, contacts by grob

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1181> at
beae944698ee029cace6bdb198c5d0716962e5aa, on treewide/other-2 at
eee2d24bb034d9d7bcdd36a0c28e6b970afeeeaf.  All jobs ran on
`ubuntu-latest` (GNU/Linux, amd64) with the LilyPond 2.26.0 of the
project's flake.

`mutopia-review-1181b/` holds the scripts, taken from
`mutopia/2026-12-24-review-1189` (engrave.sh, wrap.sh, color.scm,
scan.py, classify.py, gaps.py, pagehash.py, midi-notes.py):

- `jobs.json`: 97 jobs.  The 44 pieces at the base, each commit with the
  pieces it changes, and, for the commits of PS-chopin-25-02, EmmettDD/bmh,
  and SorF/O2/sor_op2_2 before their update, the state with the update
  applied: convert-ly 2.26.0 as the build does (`convert-only.sh`), the
  hand edits of the update (`patches/post-*.diff`, plus `post-keile.py` for
  PS-chopin-25-02), and `nix fmt`.  Applied to the parent of each update,
  this gives the update byte for byte.  The rest are variants
  (`patches/*.diff`) named in `run.txt`.
- `classify.py`: digits whose centre lies outside the staff count when
  they touch its lines, and ties may touch their own note heads.

## Runs

- 51543589307 (commit 2f59869): the base, each commit, and the pre-update
  states, A4 and letter, with a contact report per grob, staff gaps, page
  hashes, and MIDI notes.  Failure: the 10 PS-chopin-25-02 pre-update jobs
  did not patch (the hand edits needed `post-ps-a.diff` and
  `post-keile.py`), and the check job, which merged the head into
  origin/strict-ci, stopped on conflict markers.  Every other job
  succeeded.
- 51549778333 (commit 90b8bfc): the PS-chopin-25-02 states before
  42a4732bb and the variants its messages cite (x4, x5, x9a to x9c, x11,
  x13, x14, x26, post-ps-noklammer, the five minimum-Y-extent variants
  mye5-*, wfi-hs0), and `make --keep-going check` for the 44 pieces at
  beae94469 in the C locale.  Success; check exits 0.
- 51551674614 (commit 2cf418c): variants that remove the appearance code
  near head contacts the description does not list (d706-mr, d706-mr0,
  nacht-h, nacht-hf, tantum-bp, tantum-mv, tantum-pad, glad-st,
  sor3-st).  Success.

## Outcome

Every update reproduces from its parent with convert-ly 2.26.0 and
`nix fmt` apart from the hand edits its message lists, no commit changes
MIDI notes after a piece first engraves, and the warning, byte-identity,
and PS-chopin-25-02 contact claims checked hold.  The pull request is not
ready:

- 10a4ccce2 says no contact appears without `\RESTEXO`, but the rest of
  bar 20 touches the fake rest `\MUREST` (page 5, both papers); the
  `\MUREST` glyph also crosses staff lines from 5b8b4fbd0 on (d706-mr,
  d706-mr0).
- Appearance code causes contacts the description does not list:
  TantumErgo `\BEAMPOS` and the `\hspace #-3` of `\MOVEMENT`
  (tantum-bp, tantum-mv), SousaJP/TheGladiator stem directions and the
  `s64` shift (glad-st), and the `\hspace` and `\fontsize` of the
  DieNacht lyrics written as text scripts (nacht-h, nacht-hf).
- cdaa60224 makes the text crescendo of wfi touch a span bar on letter
  page 2 without saying so; 01df3af85 removes the `\hspace #9.5` that
  causes it, after cdaa60224 instead of before it (wfi-hs0).
- Smaller message and description omissions: ebc193e9c bundles the
  `\parenthesize` fix into the update, 004172d0c omits "scen" along a
  beam in letter-PS-i page 3, 6d8885063 omits the unwarned compression
  of page 4 of both wfp files, b2f373a33 counts 29 remaining `DYNEXO`
  calls where there are 32, and several head contacts by default
  placement are missing from the description.
