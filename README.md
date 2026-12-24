<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Third fix round of MutopiaProject pull request 1220: minimal layout commits with LilyPond 2.26.0

Third fix round of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
after the commit-angle review 1220d (mutopia/2026-12-24-review-1220d, runs
51638705054 and 51641632737) of f060ae2df.  The chain is rebuilt on
3e610b4e9, the head of #1218, with only the layout code that causes a
problem at its place removed: the rialto_ripples bar 36 stem commit and
the autumn sonnet `\break` and `\noBreak` commit are dropped, the
rialto_ripples voice commit keeps only its bar 2 hunk, and the autumn
commits before the update run voices, beam, `ragged-bottom`, staff size,
`\hspace #-10`.  Nothing was pushed to MutopiaProject:
`mutopia-fix-1220/fix1220.bundle` holds the chain on master d3de81b29 as
`refs/heads/tmp-fix1220-bundle`.  The scripts come from
mutopia/2026-12-24-fix-1220b.  All jobs run on ubuntu-latest (GNU/Linux
amd64) in the Nix dev shell of the project, with LilyPond 2.26.0.

## Runs

- 51645410658
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51645410658>,
  commit cfecb71: success.  Chain 404f830a2, with the `\hspace #-10`
  commit after the beam commit, and variants: autumn-x0 and autumn-x1
  (`\hspace` removed at the base and after the voices commit), autumn-z3
  and autumn-z4 (`ragged-bottom`, then the staff size, removed after the
  beam commit), and autumn-b (the head without the sonnet `\break` and
  `\noBreak`).  Outcome: removing the `\hspace #-10` takes no contact
  away right after the beam commit (autumn-3) or after `ragged-bottom`
  (autumn-4 against autumn-z3), only after the staff size (autumn-h
  against autumn-z4: the letter score cello naturals of bars 8 and 18
  go, the letter solo flat of bar 21 comes); before the beam commit it
  also clears the bar 140 stub (autumn-x0, autumn-x1).  autumn-b changes
  no collision or warning and brings solo pages 5 and 6 closer.  Without
  `ragged-bottom` at staff size 18 (autumn-z3) the compression warnings
  go but the same pages stay closer than basic distance.
- 51681472544
  <https://github.com/yzhou216/runner-sandbox/actions/runs/51681472544>,
  commit af5fb47: success.  Chain afb77a4c1 in the final order, which has
  the tree of the final head 554eebf6a at every commit (only the
  messages differ).  The state of each commit before an update is the
  update with a patch (autumn-0 to autumn-4, rialto-0 and rialto-1); the
  old-syntax commits fail at convert-ly (`old-relative`); KV594 and
  REMIX_AE_I engrave only with the changes of #1180 and #1185; the
  header-only pieces have byte-identical MIDI files at master, parent,
  and commit.  The update commits reproduce except for the hand edits of
  their messages, nix fmt is clean at every commit, and the MIDI notes
  are the same between each parent and commit.

The compressed-page and collision lists of the pull request description
come from `out/reports/STATE/gaps.tsv` and `out/collisions/STATE.raw.tsv`
of these runs, with tuplet numbers mapped to bars by the nearest note
head.
