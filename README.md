<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject PR 1191 (LullyJB/sceaux-2.26): review engravings, collisions, variants, and strict CI check with LilyPond 2.26.0

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1191> at
89f98011f and at 264ba92ac, its rebase onto master d3de81b29 with the same
patches and messages.  The four piece trees are identical at both heads.
Everything is in `mutopia-review-1191/` and
`.github/workflows/mutopia-review-1191.yml`: `jobs.json` names each job (a
commit, its pieces, files it drops, patches from `patches/`, and the
locale), `engrave.sh` engraves a job with the build of the tree, A4 and
letter, and runs a colored second pass whose contacts `scan.py` measures
and `classify.py` sorts.  `run.txt` and `tasks.txt` select the jobs and
tasks of a push.

## Runs

- 51540787012 (6290dd2): round 1 at 89f98011f, 28 jobs.  Heads h05, h08,
  h22, h56s (score), h56a, h56b, h56c (parts); variants v-nodir, v-invis,
  v-nomidi, v-noragged, v-nospacing, v08-vs36, v08-novs10, v08-noargvs,
  v08-notitlevs, v22-staffstart, v56-staffstart, v56-nobreaks-s,
  v56-nobreaks-p; locale runs u22-c, u22-u, h22-u, u56-c, u56-u-s,
  h56-u-s, u56-u-p, h56-u-p.  The check job failed in its own merge step
  (strict-ci already held the head).
- 51548147906 (ff753e7): round 2 at 264ba92ac, 14 jobs.  Heads r05, r08,
  r22, r56s, r56a, r56b, r56c, scanned with `scan.py` fixed to skip glyphs
  without contours (spaces), which round 1 counted as boxes of ink;
  variants vo22, vo56s, vo56p (default page breaker), vx22h, vx22t
  (TextScript overrides of the LWV22 dialogues), vt0508, vt08a (title and
  argument vspaces).  The check job failed on a `git diff` option of this
  workflow.
- 51549308103 (38b3fa4): check only.  strict-ci 945bd2136 contains
  264ba92ac; `make --keep-going check` for the four pieces in the C
  locale exits 0.

## Outcome

- Outputs at 264ba92ac are byte-identical to those at 89f98011f.
- Head collisions after the fix: LWV05 22 (lyrics), LWV08 0 (and one
  edge: letter page 1, ink to y=792.96 of 792), LWV22 90 (Clef and
  ClefModifier 86, Flag and LedgerLineSpanner 4), LWV56 score 1225, parts
  1265.  The round 1 TextScript contacts of LWV08 and LWV56 and the Page
  contacts of the LWV56 parts were spaces.
- v-nodir: LWV05 and LWV08 byte-identical without `*score-directory*`.
  v-invis: fatal without moving `\invisible`.  v-nomidi: MIDI identical
  without the `\midi` staff groups; "cannot create context" 2, 2, 15 and
  59 per paper.
- v08-noargvs and vt08a: no over-full first page in either paper, no
  edge, no collision.  vt0508: LWV05 compression moves to other pages.
- vo56p: no over-full part page (head: tambour, trompette, timbales).
  vo22, vo56s: silent compressed pages remain.
- vx22h, vx22t, vo22: the 8 "insane spring" programming errors remain.
- u22-c, u56-c: the add-file commits fail in the C locale with
  make-regexp "Invalid preceding regular expression"; the C.UTF-8 runs
  are byte-identical to the head.
