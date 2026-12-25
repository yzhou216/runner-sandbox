<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia: review of #1183 (treewide/entries) at 1c1894606 and e59e763c6, head first

Engraves, with LilyPond 2.26.0 on ubuntu-latest, A4 and letter, with
point-and-click, the 9 pieces of MutopiaProject#1183 at its head
1c1894606, the k130 states of the restacked head e59e763c6 (which adds
0b0ec2313, "remove the staff size of the score"), the parents of the
commits whose messages claim page or contact changes, and the variants
in mutopia-review-1183e/patches; measures contacts, staff and system
gaps, pages, ink outside the page, and MIDI notes against the published
archives (midicmp.py fails on the 10-sharp key signature of the k130
horn MIDI files, so k130 was compared offline).

Runs, on ubuntu-latest:

- 51704184312 (workflow mutopia-review-1183e, states.json): head
  1c1894606 of all 9 pieces, variants k130-sz, hall-copy, n1-v2sz,
  n1-v2pb, n1-v2nb, n1-v2bb, n3-sz, n6-sz, and parents for 02943bd0d,
  aa80c306a, 9151d2ec8, 2053d1f35, 8d81d9171.  All engrave; h-k130 fails
  only in midicmp.py.  51703931888 was cancelled for a MIDI name fix.
- 51706616591 (workflow mutopia-review-1183e-2, states2.json): k130 at
  e59e763c6, a6d357e3f, 0b0ec2313, 439e9f7b1, 941f05815, 8c622ebd9, and
  variant k130-brk.
- 51707845570: variant k130-lowdyn (e59e763c6 without \lowerDynamics at
  violin1-i.ly:187, violin2-i.ly:166, violin2-iv.ly:280): the 4 dynamics
  on staff lines go away, nothing else changes.
- 51708653397: op76-n3 at e59e763c6 and variant n3-brk (without the 16
  \break after \bar "||" in ii-*.ily): letter score 15 pages instead of
  16, compressed letter pages 8 and 9 instead of 8 and 10.
