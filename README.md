<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1220 at db7caf74b with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>,
branch remaining-failures at db7caf74b65db81240a3546c6f72ad9f53e6b039 on
catalog-keys at 5fa3f06f7b7c392a904b76f57d8ed23f39b15d48, 11 commits.  All
jobs run on ubuntu-latest (GNU/Linux amd64) in the Nix dev shell of the
project, with LilyPond 2.26.0.  The scripts are in `mutopia-review-1220c/`;
`mkstates.py` writes `states.json`, and `patches/` holds the variants.

## Runs

- 51566171814 <https://github.com/yzhou216/runner-sandbox/actions/runs/51566171814>:
  each piece at its base and at each commit, KV594 at the head of
  treewide/other-2 (#1180) and REMIX_AE_I at the head of treewide/pitch
  (#1185) with and without the commit of #1220, and 16 variants at the
  head; make check targets for each state; contacts, pages, systems, MIDI;
  MIDI of rialto_ripples and autumn against the old site; convert-ly and
  nix fmt reproduction.  All jobs succeed.  The update commits stop at
  old-relative in this reproduction, so run 51570031933 repeats it.
- 51570031933 <https://github.com/yzhou216/runner-sandbox/actions/runs/51570031933>:
  the guitar 2 stem variant of rialto_ripples split into bar 2 (rv-g2a)
  and bar 36 (rv-g2b); reproduction with old-relative deleted first (both
  update commits reproduce apart from the octave edits their messages
  list); digits on staff lines classified inside or outside the staff.
- 51571783576 <https://github.com/yzhou216/runner-sandbox/actions/runs/51571783576>:
  digits again with the nearest note of each; the compare job fails as
  the run engraves a variant without its parent, and the hrn3 digits job
  fails by design (renamed to skip it).

## Outcome

Messages hold; MIDI matches the old site as the description says; the
update commits reproduce.  The autumn collision list of the description
misses two cello part contacts and marks two others as score only.  The
bar 32 tie of rialto_ripples goes when the bar 36 stem direction of
guitar 2 is removed (respacing).
