<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# mutopia: fix round 2 of MutopiaProject#1190 (auto-beam), states, update-applied variants, and strict check

Session for the second fix round of
<https://github.com/MutopiaProject/MutopiaProject/pull/1190>
(`treewide/auto-beam`), after the review in session
`mutopia/2026-12-24-review-1190` (README 86639db).

`mutopia-fix-1190b/branch.bundle` holds the rebuilt branch as
`refs/heads/fix1190b`, on `treewide/guile` (the base in `run.txt`), and the
variant commits as `refs/heads/var/NAME`.  A variant named `PIECE-uN` is a
state of the branch at which the piece does not engrave, with the fix
commits that later make it engrave and the update of the piece (convert-ly
2.26.0, `nix fmt` and the hand edits of the update) applied, so that each
such state can be compared with the one before it.

`states.json` lists the states.  Each state is a commit of the branch, a
variant commit, or a patch of `patches/` applied to a state, and is
compared with its parent.  The workflow `mutopia-fix-1190b.yml`
(trigger `mutopia-fix-1190b/run.txt`) engraves, for each piece, every state
of it with the build of its commit, LilyPond 2.26.0 and point-and-click,
both papers, and runs the measure, compare, headinfo and crops scripts and
the reproduce and fmtpiece checks of the review session, copied here
unchanged.  With `strict: yes` it also merges the branch into the current
`strict-ci` with the directories of the 70 pieces (`pieces.txt`) taken
from the branch, and runs `make --keep-going check` for them in the C
locale.

## Runs

- Round 1, <https://github.com/yzhou216/runner-sandbox/actions/runs/51646595801>:
  the states of the changed pieces, the variant chains of the states that
  do not engrave, the variants of the letter breaks of chp-10-01
  (`chp-let-*`) and its Text offsets (`chp-text-*`), and the variants of
  the offsets of recuerdos (`rec-*`).
- Round 2, <https://github.com/yzhou216/runner-sandbox/actions/runs/51682021264>:
  the states of recuerdos with its new commits, the chain chp1-u7 to
  chp1-u9 of the letter break commits of chp-10-01, and variants of its
  head without one Text call each (`chp-tc1` to `chp-tc12`) and without
  all twelve (`chp-tc-all`).
- Round 3, <https://github.com/yzhou216/runner-sandbox/actions/runs/51684542787>:
  the chain chp1-u9 to chp1-u10 of the commit of chp-10-01 that removes
  the Text calls of bars 48 and 66.
- Round 4, <https://github.com/yzhou216/runner-sandbox/actions/runs/51685416973>:
  the strict check of the rebuilt branch, with no piece states.  The
  first attempt, <https://github.com/yzhou216/runner-sandbox/actions/runs/51685111166>,
  stopped at a log line of the strict job that named the branch of the
  bundle instead of its fetched name.
- Round 5, <https://github.com/yzhou216/runner-sandbox/actions/runs/51719158916>:
  the head of each of the 70 pieces, scanned for the slur and
  tie contacts with ledger lines that the rule decisions of 2026-12-25
  count, and chp-10-01 without its two break commits (chp1-nb) and with
  one break of the letter file removed each (`chp-br*`).
- Round 6, <https://github.com/yzhou216/runner-sandbox/actions/runs/51722127039>:
  variants that remove the code acting on the slurs and ties
  that touch ledger lines in moonlight (`moon-*`), chp-10-05 (`c5-*`),
  french-suite-5, Tschaikowsky-op37.1, GlazunovReveries, bwv1030 and
  BeethovenSymphony3, and for chp-10-01 the chain chp1-u7 to chp1-nb,
  one Text call removed each from chp1-u7 (`chp-tcu*`), the break after
  bar 51 removed from chp1-u7, the Tie call of bar 47 removed, and one
  system detail of page 5 of the letter file removed each (`chp-sd*`).
- Round 7, <https://github.com/yzhou216/runner-sandbox/actions/runs/51729164871>:
  the rebuilt branch, with the new commits of french-suite-5,
  moonlight, Tschaikowsky-op37.1 and chp-10-05 and their parents, the
  heads of these pieces and of chp-10-01, the update-applied chains
  sym3-v0 to sym3-v1 and chp1-v0 to chp1-v3, moonlight with the earlier
  tieDown variant (moon-t), the Tie call of bar 47 removed from the
  letter file of chp-10-01, and the strict check.  Three attempts,
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51726499704>,
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51727705525>
  and <https://github.com/yzhou216/runner-sandbox/actions/runs/51728240695>,
  were cancelled before any job ran, to add commits of chp-10-05 and
  chp-10-01.
- Round 8, <https://github.com/yzhou216/runner-sandbox/actions/runs/51760129607>:
  the branch rebuilt after round 7, with the \tieDown of the
  second voice of bar 166 of moonlight3 kept and the Tie call of bar 47
  removed from both files of chp-10-01: the moonlight commit and its
  parent, the update-applied chain chp1-v2 to chp1-v3, the heads of
  moonlight and chp-10-01, and the strict check.  The first attempt,
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51758410075>,
  passed the strict check, but its piece jobs stopped where the Python
  environment of the analysis failed to build at the newest nixpkgs
  (mupdf 1.28.5); the workflow now takes that environment from the
  nixpkgs that the flake of the project locks, 9166c1c574e3.
- Round 9, <https://github.com/yzhou216/runner-sandbox/actions/runs/51761943315>:
  the branch with a commit that removes the \tieDown at the
  start of the lower staff of chp-10-01, which sets the ties of bars 21,
  49 and 65 onto ledger lines: the update-applied chain chp1-v4 to
  chp1-v5, the head of chp-10-01, and the strict check.
- Round 10, <https://github.com/yzhou216/runner-sandbox/actions/runs/51794621679>:
  the branch rebuilt with the \tupletSpan of contrapunctusXVI
  and contrapunctusXVII kept: the heads of all 70 pieces, the
  update-applied chain cp17-v0 to cp17-v1 before the head of
  contrapunctusXVII, and 44 patches on the heads, each of which removes,
  in one piece, the forced accidentals (acc-), the explicit directions
  (dir-), the font commands (font-) or the manual beams (beam-) of the
  objects that touch at the head; and the strict check.
- Round 11, <https://github.com/yzhou216/runner-sandbox/actions/runs/51801969059>:
  the branch rebuilt with 19 commits that remove forced
  accidentals, explicit directions and manual beams found in round 10:
  for each of the 16 pieces they change, the chain from the head of
  round 10 (old-) through the update-applied states after each new
  commit (new-); then, on the new heads, the chains that remove the
  offsets or padding acting on a touching text or script and then its
  direction (x1- to x3- of bwv659, bwv662, Traviata_01, chp-10-05 and
  k379), the font commands of the heading Var. II of k379 (f1- to
  f3-), the forced sharp of bar 123 of bwv616 (acc2-), and for
  moonlight the slur shapes that run past the right margin of page 15
  of moonlight3 (c1-), then the offsets of three markups (c2-), then
  their directions (c3-); and the strict check.
- Round 12, <https://github.com/yzhou216/runner-sandbox/actions/runs/51837411520>:
  variants of the update-applied state before the commits of
  round 11 that remove forced accidentals, directions and beams, with no
  strict check.  For each candidate removal, the state with it is
  compared with the state without it: the offsets, padding, tie
  positions, stem lengths, shapes and slur or tie directions that act on
  an object that touches another (r12-o-), the forced accidentals,
  directions, font commands and the beam of round 11 again, after the
  offsets and padding they share a contact with (r12-544- to r12-ml-),
  the rename of the markup command vspace in BuxWV69, NineGermanArias,
  GloriaInExcelsisDeo and Sonataduodecima (r12-bux-, r12-nga-, r12-glo-,
  r12-son-) and the TupletNumber stencil in place of an empty
  tupletNumberFormatFunction in bwv1030 and bwv851a (r12-1030-,
  r12-851-).  The scan no longer counts the tip of a bracket at the end
  of its thin line, nor custodes on staff lines.
- Round 13, <https://github.com/yzhou216/runner-sandbox/actions/runs/51867879379>:
  the update-applied state before the commits of round 11
  of each of the 70 pieces (r12-...-0 or r13-...-0), measured with a
  scan that turns a page whose staves are not found upright by the
  quarter turn that puts its clefs at the left (round 12 and before
  measured the landscape organ pieces upside down, so that their
  systems split at the brace, and did not turn bwv687 at all), counts
  note heads that overlap other than as merged unisons, thirds in one
  column or seconds on the two sides of a stem, counts digits that cross
  the top or bottom line of a staff, and leaves out spanner lines across
  bar lines; on these states, in the pieces with compressed pages,
  each break, page-breaking setting, paper and layout setting, staff
  size and vertical spacing override of a file that feeds an output
  file with compressed pages, removed alone (r13p-); joint removals of
  settings that act on one object (r13j-); each of the 19 commits that
  remove forced accidentals, directions and beams in round 11 on the
  state before it (r13x-); and the two bwv687 variants of round 12.
- Round 14, <https://github.com/yzhou216/runner-sandbox/actions/runs/51871903346>:
  the update-applied state before the update commits of the
  branch rebuilt with the commits of round 12 (r14-...-0), with the same
  scan as round 13, and on these states the removal of the \shiftOn or
  the force-hshift override in effect at note heads of two voices that
  overlap: 5.Inquietude \noteShift (r14h-Inq-ns), bwv544 \shiftOn of the
  second soprano, alto and tenor (r14h-544-), bwv617, bwv659, bwv662,
  bwv681 and nr3 \shiftOn (r14h-617-so to r14h-nr3-so) and the
  force-hshift override of the lower staff of chp-10-01-a4.ly
  (r14h-chp1-fh).
- Round 15: the commits of round 11 and 12 (forced accidentals,
  directions, beams, offsets and the like, before the updates), split
  into single-line steps applied one at a time in commit order and, in
  a commit, in line order, each step compared with the step before it,
  all with the update of the piece applied (r15-<piece>-N; a commit that
  changes several top-level files, each its own output file, takes one
  step of each file per state).  A step that clears nothing after the
  steps before it shows code that a commit removes where an earlier
  removal already cleared the problem.
