<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Two fix rounds of MutopiaProject pull request 1220: layout commits, collisions with LilyPond 2.26.0

## Round 1

Fix round of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
after the review on mutopia/2026-12-24-review-1220.  The new commits are
not pushed to MutopiaProject: `mutopia-fix-1220/fix1220.bundle` holds them
on master d3de81b29, as `refs/heads/tmp-fix1220-bundle` at e060686ce.  The
messages were reworded afterwards to cite the run; every commit keeps its
tree, and the head with the final messages is 36a5ebfd9.  The scripts in
`mutopia-fix-1220/` come from mutopia/2026-12-24-review-1220, except
classify.py and `local/`.  All jobs run on ubuntu-latest (GNU/Linux
amd64) in the Nix dev shell of the project, with LilyPond 2.26.0.

### Run

51539243857
<https://github.com/yzhou216/runner-sandbox/actions/runs/51539243857>:
success.

- States of `mutopia-fix-1220/states.json`: the commits of the bundle that
  change rialto_ripples, autumn, KV594, and REMIX_AE_I, and 250796c1d with
  patches, which give the parent and the commit of each change made before
  an update with that update applied (rialto-p and rialto-c, autumn-p and
  autumn-c0 to autumn-c2).
- The old-syntax commits fail at convert-ly (`old-relative`).  rialto-c
  drops the 4 voice warnings of rialto-p and keeps its 162 contacts;
  autumn-c0 drops the 10 compression warnings of autumn-p; autumn-c1
  removes the 4 tie and tremolo contacts and autumn-c2 the 2 beam and bar
  line contacts, adding none.  MIDI notes are the same between each parent
  and commit, and at the head the same as the old site.  The bundle heads
  render the same pages as 250796c1d with the patches.
- KV594 and REMIX_AE_I fail only check-pieces at their commits and
  parents; with the patches of #1180 and #1185 the parent fails
  check-typesetters or check-instruments and the commit passes.
- reproduce: both update commits reproduce except for the hand edits of
  their messages; nix fmt is clean at every commit; lint-commits passes.
- classify.py sorts the head contacts: out/collisions/summary.txt.  The
  crops step overwrote `out/collisions/STATE.tsv` with the crop index
  (same prefix, fixed in the workflow afterwards); `STATE.raw.tsv` and the
  index hold the rows.

### Local

`local/bars.ily` with the LilyPond of the host (2.27.6, used only for the
bar of each source location) and `local/bars.py` on the PDFs of the run
give the bar of each collision: `local/rialto-bars.tsv` and
`local/autumn-bars.tsv`.

## Round 2

Second fix round, after the commit-angle review on
mutopia/2026-12-24-review-1220b (runs 51544467370, 51547810749, and
51549740939) and the head-angle review 1220c (runs 51566171814,
51570031933, and 51571783576).  The round works from db7caf74b, the
previous head of the pull request, on 5fa3f06f7, the head of #1218.  It
adds commits before each update: rialto_ripples `\voiceOne`,
`\voiceTwo`, and `\oneVoice` in place of the other stem directions and
the stem directions of bar 36 removed; autumn without
`set-global-staff-size 18`, without the `\break` and `\noBreak` of
SonnetAutumnThree, and without the `\hspace #-10` of SonnetAutumnTwo.
The chain was tested as 334de5cb4 (`refs/heads/tmp-fix1220-bundle` in
`mutopia-fix-1220/fix1220.bundle`, reproduce runs on a72784323 and
e2a73f59d); the final messages give f31fe95ce, with the same tree at
every commit.  Nothing was pushed to MutopiaProject.

### Run

51589981875
<https://github.com/yzhou216/runner-sandbox/actions/runs/51589981875>:
every engrave job and the reproduce job succeeded; the compare job
failed only at the exit status of its filecmp step, which ends with the
status of its last diff, so the crops job was skipped.  The outputs of
compare uploaded.

- States of `mutopia-fix-1220/states.json`, 43 in all: rialto-0 to
  rialto-2 and autumn-0 to autumn-5, which are db7caf74b with the
  cumulative patches of `patches/` and give each commit before an update
  with that update applied; rialto-h and autumn-h, the heads; rialto-o1
  to rialto-o3 and autumn-o1 to autumn-o6, the old-syntax commits, which
  fail at convert-ly (`old-relative`); kv594 and remix at their parents
  and commits, without and with (`-0x`, `-1x`) the changes of #1180 and
  #1185; and the Sousa pieces, mozart-hrn-3, and romanze-op28-2 at master
  (`-m`), parent, and commit.
- rialto-1 drops the 4 voice warnings and keeps the 68 contacts;
  rialto-2 removes the bar 32 tie on a head and the bar 33 ties across
  ledger lines of the score and adds the tuplet numbers of guitar 2 bars
  9 to 11 in the score; rialto-h changes no contact.
- autumn-1 and autumn-2 remove the 4 tie and tremolo and the 2 beam and
  bar line contacts.  autumn-3 drops the compression of A4 score pages
  12, 17, and 18 and letter 1 and 11, compresses letter 3, 18, 19, 24,
  and 25, removes 7 accidental contacts and adds 2 (autumn2d.ly:22).
  autumn-4 has no warning.  autumn-5 changes no contact.  autumn-h puts
  the sonnet of the second movement past the right edge of A4 pages,
  removes 2 cello accidental contacts of the letter score, adds 1
  (autumn2.ly:31), and gives the letter score 25 pages.
- MIDI notes are the same between each parent and commit; the
  header-only pieces have byte-identical MIDI files at master, parent,
  and commit, and their master and parent pages render the same.  PDFs
  differ byte for byte between any two states because point-and-click
  is on.
- reproduce: both update commits reproduce except for the hand edits of
  their messages; nix fmt is clean at every commit; lint-commits passes.

`local/` and the scratch scripts that map tuplet numbers to bars by the
nearest note head stayed outside the branch.  Mapping by the staff link
moved letter solo page 5 tuplets from bar 109 to bar 111 in the review,
which the note heads do not confirm.
