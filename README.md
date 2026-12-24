<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Fix round of MutopiaProject pull request 1220: voices, beam, collisions with LilyPond 2.26.0

Fix round of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
after the review on mutopia/2026-12-24-review-1220.  The new commits are
not pushed to MutopiaProject: `mutopia-fix-1220/fix1220.bundle` holds them
on master d3de81b29, as `refs/heads/tmp-fix1220-bundle` at e060686ce.  The
messages were reworded afterwards to cite the run; every commit keeps its
tree, and the head with the final messages is dda9a9735.  The scripts in
`mutopia-fix-1220/` come from mutopia/2026-12-24-review-1220, except
classify.py and `local/`.  All jobs run on ubuntu-latest (GNU/Linux
amd64) in the Nix dev shell of the project, with LilyPond 2.26.0.

## Run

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

## Local

`local/bars.ily` with the LilyPond of the host (2.27.6, used only for the
bar of each source location) and `local/bars.py` on the PDFs of the run
give the bar of each collision: `local/rialto-bars.tsv` and
`local/autumn-bars.tsv`.
