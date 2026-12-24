<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Commit-by-commit review of MutopiaProject #1220 (remaining-failures) at f060ae2df

Session of 2026-12-24 on ubuntu-latest with LilyPond 2.26.0 of the
project flake.  `mutopia-review-1220d/states.json` lists the states: each
commit of the pull request and its parent, with the hand edits of the
update commit applied in the old syntax (`prep.sh`) for rialto_ripples and
autumn, which do not convert before their update, and variants
(`variants/`).  Each state engraves A4 and letter with point-and-click
links; `measure.py`, `links.py`, and `compare.py` give warnings, pages,
MIDI notes, ink outside the page, and ink contacts (distance 0 or shared
area) matched by the source of the nearest note head.

- Run 51638705054: every state, the reproduction of both update commits
  (convert-ly 2.26.0 and nix fmt, empty diff for 1614d1a29 and d2465a403),
  nix fmt at each commit (clean), and make check on strict-ci 4c9734611
  for the nine pieces (passed).
- Run 51641632737: autumn variants removing the \hspace #-10 or the
  \break and \noBreak of the sonnet at ed1416cf9, 2e18c3ea8, and
  b5bdcb073.

Outcome:

- 2c7155c0d removes no problem (r2 to r3: pages change, no contact or
  warning changes).
- In ca26da9bd only the guitartwomelody hunk changes contacts; the two
  guitaronebass hunks change no rendered page, and the guitarthreebass hunk
  changes pages but no contact.
- autumn: ragged-bottom alone causes the compression at 2e18c3ea8
  (a2-norb); the \break and \noBreak remove a problem only before
  2e18c3ea8 (a1-nobrk); the \hspace #-10 removes contacts at b5bdcb073
  already (a3-nohs) and before 2e18c3ea8 (a1-nohs).
