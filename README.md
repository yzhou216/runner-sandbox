<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1191 (LullyJB/sceaux-2.26): review at head 0025595d8 with LilyPond 2.26.0

The workflow `.github/workflows/mutopia-review-1191c.yml` engraves the jobs
of `mutopia-review-1191c/jobs.json` (those of `run.txt`) with
`engrave.sh`, on both papers, with the build of the tree and LilyPond 2.26.0
of its flake.  A colored second run of each score gives the contacts of
`scan.py` and `classify.py`; `gaps.py` measures the gaps between staves,
and `textoverprint.py` finds text printed over text.  The check job merges
the head into `strict-ci` and runs `make --keep-going check`; the repro job
reproduces the updates with convert-ly and `nix fmt`, and lints the
commits.

## Runs

- <https://github.com/yzhou216/runner-sandbox/actions/runs/51644502720>
  (abe0a62): heads h05, h08, h22, h56s, h56a, h56b, h56c; cause variants
  v0508-*, v22-*, v56*-*; variants c-* that put back what the commits
  remove; check; repro.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51681457515>
  (bc18c74): v0508-rbonly, v22-noinc, and t22-*, LWV22 with one act each.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51682367423>
  (e712830): v22-noempty, v22-noline, v22-nohs, v0508-ver.  Run
  51682347713 (554c99e) was cancelled; its v0508-ver patch was broken.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51682986463>
  (4353dd3): v08-blank, v08-end, v08-ver, h08-again.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51683370180>
  (fdc0be8): t-*, the heads, v22-noempty and v0508-rbonly with
  `textoverprint.py`.
- <https://github.com/yzhou216/runner-sandbox/actions/runs/51683970220>
  (dce6aa7): r08-1 to r08-8, the LWV08 head eight times, with the
  processor of each runner.

## Outcomes

- The heads match the description: pages, 91, 52, 37, and 14 MIDI files
  with the published notes, collisions (LWV22 90, LWV56 score 1101, parts
  1153), and the compressed pages of LWV22 and LWV56.  Check exits 0;
  every update reproduces apart from the hand edits of its body; `nix fmt`
  is clean at each commit; lint-commits passes.
- `ragged-bottom = ##t` of LWV05 and LWV08 `common/common.ily` causes all
  their compression warnings: without it (v0508-norb, v0508-rbonly, which
  are byte-identical) only the `\version` warnings remain.
- The 8 "insane spring" programming errors of LWV22 come from `\line { }`
  in `ACcollation.ily` and `\hspace #1` in `BDacteII.ily`, elements of a
  `\markuplist` with no height (t22-AC, t22-BD, v22-noline, v22-nohs).  At
  the head, text prints over text on A4 pages 16 and 45 and letter page 16,
  and the heading Aglante is on the last line of a paragraph on letter page
  46.  v22-noempty has no programming error, no overprint, the same MIDI
  files and contacts, and changes only these pages.
- The InstrumentName overrides left in LWV56 `staffStart` join the incipit
  staff of 5-4 to its staff (A4 page 73, letter page 72); v56s-noinc
  removes that contact and no other.  In LWV22 (v22-noinc) they change no
  count.
- Removing the edition's minimal page breaker of LWV22, the spacing
  variables of LWV22 and LWV56, or the clef and InstrumentName overrides
  does not reduce the compressed pages or the clef and flag contacts.
- A `\version` statement in `lwv05.ly` and `lwv08.ly` removes the 4
  warnings and changes no output (v08-ver, and LWV05 in v0508-ver).  The
  LWV08 A4 build of v0508-ver, from the same compiled sources as v08-ver,
  breaks the pages differently from page 12 on; 15 other builds of the
  head or of variants without effect, 8 of them on five processor models,
  gave the head's PDFs.
