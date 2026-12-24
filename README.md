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
