<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1190 (treewide/auto-beam) at f88e9d534: per-commit engravings, collisions, MIDI, update reproductions, variants, and strict CI with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1190>,
`origin/treewide/guile` (aa02afd30) to `origin/treewide/auto-beam`
(f88e9d534), 182 commits, 70 pieces.  The patches are identical by patch-id
to 903231a3a..f484ddc82.

## Runs

- 51566692058: first full round, cancelled (logs copied to the wrong path,
  no source links on turned pages).
- 51568465129 (workflow `mutopia review 1190`, trigger
  `mutopia-review-1190/run.txt`): every state of the 70 pieces (the base and
  each commit that changes the piece), both papers, point-and-click on;
  measure.py, compare.py and headinfo.py; crops; reproduce.sh of each
  update with convert-ly 2.26.0 and `nix fmt`; fmtpiece.sh at each commit;
  and `LC_ALL=C nix develop --command make --keep-going check` for the 70
  pieces at strict-ci 945bd2136 (exit 0).
- 51569987518 (workflow `mutopia review 1190 variants`, trigger
  `mutopia-review-1190/variants-run.txt`): round 1 of variants of
  `variants.tsv`: inq-*, tsch-subdiv, nga-keep8, nga-keep202, v855-nodir,
  v855-b41, v855-tie, v849-notiehigh.
- 51572238648: round 2: v544-keep, cp16-notransp, cp16-nospan,
  cp17-notransp, cp17-noraise, cp17-notitle, cp17-voice, rectus-notransp,
  v855-lowup.
- 51572998598: round 3: chp1-beams, chp1-let-nopb, chp1-let-nosc,
  chp1-neutral, moon-beams, moon-avoid (moonlight3-a4.ly failed to parse;
  the other files are valid), moon1-dir.
- 51575229521: round 4: cp17-nospan, noct-nobreak, noct-nospacing.
- 51575972410: round 5: chp1-let-free, schub-nosc, sonata-nopt,
  rec-nomove.

Each variant is a patch in `mutopia-review-1190/patches/NAME.patch`
applied to the state named in `variants.tsv`, engraved with the build of
that state and compared with it.
- 51577018724: round 6: kv-nopad, kv-free.

## Results

- All 72 jobs of 51568465129 succeeded.  Every update commit renders the
  same pages as its parent where the parent engraves, reproduces with
  convert-ly 2.26.0 and `nix fmt` apart from the hand edits its message
  lists, and `nix fmt` changes no file at any commit.  The strict job exits
  0.
- bwv544 (2fe26d15c): at 229c0fcaa, 17 of the 51 Beam positions overrides
  (lines 55, 61, 68:5, 81, 85, 97, 152:5, 153:5, 196, 197, 304, 306, 356,
  360, 430, 506, 509) carry all 174 weird-stem warnings and the beam
  contacts; the other 34 carry none.  v544-keep (the 34 kept at 2fe26d15c)
  removes the beam-on-beam overlaps at lines 68 to 70 (up to 112.9 pt²) and
  152 to 154 (up to 109.7 pt²), at line 105, and the rest contact at line
  122.
- chp-10-01 (2b1a755fe): chp1-beams restores the 79 and 78 overrides at the
  head; 7 in chp-10-01-a4.ly and 10 in chp-10-01-let.ly carry the 20
  weird-stem warnings per file and the added contacts, the others none.
- NineGermanArias (f20950a22): nga-keep8 keeps system-count in hwv203 to
  hwv210: no warning, no ink outside the paper, 685 contacts against 688.
- 5.Inquietude: inq-text removes 52 contacts and adds none, inq-dyna 18 and
  2, inq-hairpin 11 and 0, inq-script 18 and 0.
- Tschaikowsky-op37.1 (4b23f77b7): tsch-subdiv changes the PDFs, 146
  contacts against 151, no warning change.
- bwv855a: v855-lowup (no `\stemUp` in the lower voice, line 223) removes
  the flag-on-flag contact of bar 40 and adds none.
- contrapunctusXVI and XVII: without `\tupletSpan 4`, 174 contacts against
  428 and 230 against 596.  contrapunctusXVII: cp17-notitle removes the
  compressed page, cp17-voice the voice warnings.
- moonlight: moon-avoid removes the 972 avoid-slur warnings; moon1-dir the
  weird stems of moonlight1; moon-beams adds weird stems.
- chp-10-01: chp1-let-free removes the compressed page 5 (page 3 stays).
- recuerdos: rec-nomove removes 54 contacts and adds 76.
- Not caused by the piece's own code: bwv849a `\tieHigh`, nocturne `\break`
  and spacing, Sonataduodecima page-turn breaking, SchubertAufDemStrom
  system-count, kv191 score spacing, chp-10-01 `\stemNeutral`.
