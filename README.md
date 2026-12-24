<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Review of MutopiaProject#1191 at 0025595d8, commit by commit, with LilyPond 2.26.0

Pull request <https://github.com/MutopiaProject/MutopiaProject/pull/1191>
(branch `LullyJB/sceaux-2.26`), range 8f4fa9363..0025595d8, 27 commits on
master d3de81b29: LullyJB LWV05, LWV08, LWV22, and LWV56.  All engraving
uses the LilyPond 2.26.0 of the repository's flake, on A4 and letter.
The scripts are in `r1191b/`.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51663388281>
  (this branch, commit a5b8fc00): `make pieces` builds of the head and of
  variants that put back what each commit removes (`r1191b/build.sh`,
  `r1191b/variant.py`), builds of each commit (`r1191b/commits.sh`),
  convert-ly reproductions of the four update commits
  (`r1191b/reproduce.sh`), and a scanner test.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51666505313>
  (branch `-r2`, f6aa789a): `nix fmt` at each commit, ink contact scans
  (`r1191b/scan.ily`, `r1191b/scan_svg.py`), and the sections of LWV22
  that give the insane spring errors (`r1191b/springs.sh`).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51668519860>
  (branch `-r3`, 6f06ac2f): crops of contacts (`r1191b/crop.sh`).
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51669223365>
  (branch `-r4`, 3b407c97): the insane spring errors of LWV22 with the
  blank markup lines removed (`r1191b/springs2.sh`).

## Outcome

- The four update commits reproduce from their parents with convert-ly
  2.26.0 (and `nix fmt` for LWV22 and LWV56), apart from the hand edits
  that their bodies list.  `nix fmt` changes nothing at any commit.
- Every commit before the move or add-file commit of its piece engraves
  nothing; the head builds every piece.
- Byte-identical as the messages say: the paper variables,
  `minimumVerticalExtent`, the `\midi` staff groups, the upcase commits,
  and a `\version "2.26.0"` added to `lwv05.ly` and `lwv08.ly`.
- `minimumVerticalExtent` warns twice for each paper size, not once.
- Without `quinte.ily`, LilyPond reports "cannot find file" and goes on:
  the build succeeds, with a different `lwv08-a4.pdf` and `lwv08-2.mid`.
- The incipit overrides `self-alignment-X = #RIGHT` and `padding = #0`
  that `staffStart` keeps put the incipit staves against the system
  bracket: 144 contacts for each paper size in LWV22 and 318 in the LWV56
  score, none without the two overrides (crops of page 12 of LWV22 A4,
  runs 51668519860).
- `autoBeaming = ##f` gives 271 of the 279 flag on note head contacts and
  47 of the 52 flag on ledger line contacts of the LWV56 score, and both
  flag on ledger line contacts of LWV22.
- The 4 insane spring errors for each paper size of LWV22 come from
  `\line { }` in `ACcollation.ily` and `\hspace #1` in `BDacteII.ily`, top
  level lines of a `\markuplist`: without both, none, with 90 pages.
- Without `ragged-bottom`, LWV05 and LWV08 stay compressed, without the
  warning.
