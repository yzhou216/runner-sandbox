<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia: review of #1182 (treewide/other-1) at 86aa1bb09, commit by commit

Engraves, with LilyPond 2.26.0 on ubuntu-latest, the base f33528d69 and
every commit of each of the 13 pieces of MutopiaProject#1182, and the
variants in mutopia-review-1182d/patches, A4 and letter, with
point-and-click; measures contacts, staff distances, pages, and MIDI;
reproduces the two update commits; runs nix fmt at each commit; and runs
make check on strict-ci 4c9734611 with the pieces of the head.

Runs:

- 51701807006 <https://github.com/yzhou216/runner-sandbox/actions/runs/51701807006>
  (mutopia-review-1182d.yml, 295ed01): 109 states of
  mutopia-review-1182d/states.json, all engraved and measured; fmt clean at
  all 86 commits; strict make check on strict-ci with the 13 pieces of the
  head passed.  The reproduce job failed on a grep without a match in
  reproduce.sh (fixed in e0984c4).
- 51703312054 <https://github.com/yzhou216/runner-sandbox/actions/runs/51703312054>
  (r2, e0984c4): reproduce only.  e104ad8ce and 46571bdd5 differ from
  convert-ly output exactly by the hand edits their messages list (the
  tagline \if \on-last-page, and ly:pitch? in trCueWhile); nix fmt changes
  nothing.
- 51706170250 <https://github.com/yzhou216/runner-sandbox/actions/runs/51706170250>
  (r2, f76468c): variants of the head h3-pb, q2-pb, s11-ppb, and s11-sc
  of mutopia-review-1182d/states2.json; the probe job failed (geom.py not
  on the path).  Without the \pageBreak commands, hwv361 has 9 compressed
  pages in place of 6 and quart18 90 in place of 62; without
  \partPageBreak, the Sym9 parts have 14 pages below 12 staff spaces in
  place of 8; without the system-count settings, only page 1 of the
  Letter brass-Horn3 changes.
- 51706749009, 51707042215, and 51707357688
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51706749009>
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51707042215>
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51707357688>
  (r3): probe.py on the PDFs of states of 51701807006, for contacts at
  full precision and for the ink outside the page.
