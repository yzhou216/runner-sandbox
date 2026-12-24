<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1180 fix rounds: engrave ee15466cd, its successor, and their variants with LilyPond 2.26.0

Session for MutopiaProject pull request #1180
<https://github.com/MutopiaProject/MutopiaProject/pull/1180>, branch
`treewide/other-2`, after the review on `mutopia/2026-12-24-review-1180` and the reviews on
`mutopia/2026-12-24-review-1180b` and `mutopia/2026-12-24-review-1180c`.
`mutopia-fix-1180/` holds the workflow inputs: `states.json` lists the
states to engrave (commits of a bundled branch, with an optional patch from
`variants/`), `head.bundle` and `strict.bundle` the commits, and
`compare.py`, `measure.py`, `geom.py`, `links.py`, and `crops.py` the
comparison and contact scan.  `states-runs-1-2.json`, `states-run-3.json`, and
`states-run-5.json` keep the states of the earlier runs.  `description.md`
is the full description of the pull request, which is longer than the
65,536 characters that GitHub takes for a pull request description.  The workflow is
`.github/workflows/mutopia-fix-1180.yml`, on `ubuntu-latest`.

## Runs

All runs succeeded.

- 51539494539: the states of fix-1180n 7044f50a2 on c2acfd8f8, with the
  variants hor56-vp, hor56-vc, hwv-2-e6ec2eb, y-ivcB, y-ivcC, y-ivcD,
  y-ivcBCD, y-ivc32, and y-ivc32BCD.
- 51542057418: the variants y-ivcBC, y-ivcBD, y-hpb3, y-hpb3851, and
  y-hpb5164.
- 51545335295: fix-1180o ee15466cd on da3996558: the commits of HWV370 from
  8e85c4ad2 and of pictures-at-an-exhibition from fa08d8ee1, the 12 pieces at
  ee15466cd, and y-ivc32 on d311dae3f; the reproduce job (the four update
  commits give the hand-edit diffs of a4bde0a20) and the strict job on
  fa8f8dd5e, strict-ci 945bd2136 with the 12 piece directories of ee15466cd
  (exit 0, no failure, no missing glyph).
- 51548765402: z-ivchC and z-ivch32 at ee15466cd: neither removes a
  contact; z-ivch32 adds four ties on dots.
- 51550213353: z-c15on, z-c17back, and z-c18on on 7fe453a97, and z-byd47 on
  d311dae3f: none removes a contact.

- 51639841861: fix-1180p 2f58feb7c on 515a2f7a3, with the trees of
  fba7dfce3: each commit of pictures-at-an-exhibition from 48a6d69a6 to
  429f61f94 (states pict-p0 to pict-p17), 983e16e20 and 61bf6368c of
  Erlkoenig_alt (erl-a, erl-b), and the 12 pieces at the head; the reproduce
  job (the four update commits give the hand-edit diffs of 9cfe55a19) and
  the strict job on 6f2dad1d6, strict-ci 4c9734611 with the 12 piece
  directories of 2f58feb7c (exit 0, no failure, no missing glyph).  The
  Great Gate commit removes 9 contacts in A4 and 13 in letter and adds 3
  slur-on-flag contacts per paper size; the other pictures commits remove
  and add the same contacts as at ee15466cd.

Superseded runs 51548720434, 51550133824, and 51550174456 were cancelled.

## Outcome

ee15466cd: 61 commits on treewide/unfold-repeats da3996558, with 10 new
commits, a new message for 23717781d (3d606996d), and four commits of
eee2d24bb dropped (8b77131a0, 76cb3cb5f, 38a6aa3c8, 247f09780).  The pull
request description lists the contacts, the gaps, and the variants behind
each commit.

fba7dfce3: 62 commits on treewide/unfold-repeats 515a2f7a3, the commits of
9cfe55a19 (ee15466cd restacked) with the Great Gate grace stems removed
after 48a6d69a6, the pictures update regenerated, and new messages for the
Fantasia context, rach page-count, and Erlkoenig doubleSlurs commits.  Its
trees are those of fix-1180p 2f58feb7c, which differs only in the message
of the Great Gate commit.  `description.md` has the full description.
