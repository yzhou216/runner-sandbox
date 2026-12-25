# Review 1220f: PR 1220 of MutopiaProject at 7970bea09, commit by commit

Read-only review of <https://github.com/MutopiaProject/MutopiaProject/pull/1220>
(range f73fd8005..7970bea09, 16 commits), LilyPond 2.26.0 on ubuntu-latest.

States (`r1220f/states-all.json`, trees in `r1220f/states/`): each commit
before an update is its own tree with old-relative removed, convert-ly
2.26.0, `nix fmt`, and the update's hand edits, built locally without
engraving; the parent of each update rebuilt this way equals the update
tree byte for byte.  KV594 and REMIX_AE_I carry the diffs of #1180
(treewide/other-2 12f6a11c2) and #1185 (treewide/pitch 6eb23632f).
`measure.py`, `geom.py` and `compare.py` come from session review-1183o;
`ana.py` adds note-head positions and digit-on-staff-line contacts.

Runs:

- 51851062459: 33 states (rialto 0, 1, u; autumn 0 to 6, u, nb without the
  manual beams of the tuplet blocks; KV594 and REMIX_AE_I with and without
  the upper PRs; five header-only pieces at master, parent, commit).
  kv594-1 and remix-1 fail as expected without #1180 and #1185.
- 51852561195: note heads and digit contacts of the rialto and autumn states.
- 51853768378: rialto-v1, the head without the beams of bar 1 of guitar 1.
- 51854435707: autumn without the SonnetAutumnThree `\break`, without its
  `\noBreak`, and without both (19:20Z joint causes); every file keeps its
  compressed pages.
- 51855056455: rialto at the head without the `\shiftOn`/`\shiftOff` of bar 4
  of guitar 3 (sa), with `\voiceTwo` for the `\stemDown` of its bass (sb), and
  both (sc).  sa clears the head overlap of bar 4 and adds four warnings; sb
  changes nothing; sc clears it with no warning.

Outcome: see the review report.  Main points: f80b201f5 adds three
tuplet-number contacts at bar 90 that its message denies; the description
omits 64 autumn and 4 rialto tuplet-number contacts with an outer staff line
from inside the staff.
