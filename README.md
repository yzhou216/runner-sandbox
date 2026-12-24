<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject pull request 1220 at f060ae2df with LilyPond 2.26.0, head first

Fresh review of MutopiaProject/MutopiaProject#1220 (`remaining-failures`,
807f8d30b..f060ae2df, on `catalog-keys` 807f8d30b, master d3de81b29).  Each
state engraves one piece with the build of its commit, A4 and letter, runs
`make --keep-going PIECES_UNDER=<piece> check`, and measures contacts,
staff and system gaps, staves, pages, and MIDI notes
(`mutopia-review-1220e/measure.py`).  The compare job compares each state
with its parent.  `mutopia-review-1220e/states.json` lists the states and
`mutopia-review-1220e/patches/` their patches.  All runs use ubuntu-latest.

## Runs

- 51640363049 (7951489), 36 states and the reproduce job: master and head
  of the five header-only pieces with page renders; rialto-0 to rialto-h
  and autumn-0 to autumn-h, the commits before each update with the update
  applied; KV594 and REMIX_AE_I with the changes of #1180 and #1185;
  variants vr-nopad, vr-nobeam, vr-nocaut, vr-graceov, vr-noshift,
  va-nospan, va-nocourt, va-voices, va-nodir, va-noprio, va-nobeam; MIDI at
  head against the old site.  All jobs succeeded.
- 51644959199 (fdc1e34), round 2: vr-b12, vr-b12t, vr-b12d (manual beams of
  the 12 bars with tuplet-number contacts), va-span1, va-span3
  (`\tupletSpan 8` per file), va-nc1, va-nc2d, va-nc3, va-ncx (courtesy
  accidentals per file).
- 51645725098 (4b49e30), round 3 through
  `.github/workflows/mutopia-review-1220e-r3.yml`: va-noskip, va-nokil,
  va-nomark.

The engrave jobs of all three runs succeeded.  The compare jobs of
51644959199 and 51645725098 fail at their last step, a `head` of
`out/pagediff/*.tsv`, as those runs have no page-diff state; the
measurements come from the `report-*` artifacts of the engrave jobs.

## Outcome

- The five header-only pieces: MIDI byte-identical to master; only the
  footer of page 1 (mozart-hrn-3, romanze-op28-2) or the last page (Sousa,
  systems up to 3.62 pt lower) changes.  KV594 changes only the tagline of
  its last page, and REMIX_AE_I renders the same.  The two update commits reproduce with convert-ly and `nix fmt`
  apart from the octave edits their messages list.
- rialto_ripples: vr-nocaut (the six `!` and `?`) removes the compressed
  letter pages of guitars 2 and 3 (system gaps 7.37 and 7.72 staff spaces
  become at least 8.87) and changes no contact.  vr-b12 (the manual beams of
  bars 57 to 59 of guitar 1, 9 to 11 and 97 to 99 of guitar 2, and 25 to 27
  of guitar 3) removes all 48 tuplet-number contacts and adds 109
  tuplet-bracket contacts with staff and ledger lines; vr-b12t and vr-b12d,
  each of the two beams of those bars alone, change nothing.
- autumn: va-span1 and va-span3 remove the 16 and 64 tuplet-number
  contacts; va-span1 adds the hook of the bracket of bars 49 and 50 on the
  trill of bar 50 (four PDFs); va-span3 adds a slur on the bracket line in
  bar 77 (A4 solo page 4) and compresses page 18 of the A4 score.  va-nc2d
  removes the cello natural on the slur at `autumn2d.ly:22` and changes
  nothing else.  va-nc3 removes the natural on the slur of bar 90 and the
  three slurs on heads of bar 59 (letter solo) and the compression of
  letter score pages 24 and 25, and compresses page 23.  va-nc1 removes the
  compression of page 6 of the letter solo part.  va-ncx, va-voices,
  va-nodir, va-noprio, va-nokil, and va-nomark remove no problem.
  va-noskip (`skipBars`) removes the compression of pages 3 and 4 of the
  A4 cello part and compresses six other part pages.
