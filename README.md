<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# MutopiaProject #1180 fix round: engrave ee15466cd and its variants with LilyPond 2.26.0

Session for MutopiaProject pull request #1180
<https://github.com/MutopiaProject/MutopiaProject/pull/1180>, branch
`treewide/other-2`, after the review on `mutopia/2026-12-24-review-1180`.
`mutopia-fix-1180/` holds the workflow inputs: `states.json` lists the
states to engrave (commits of a bundled branch, with an optional patch from
`variants/`), `head.bundle` and `strict.bundle` the commits, and
`compare.py`, `measure.py`, `geom.py`, `links.py`, and `crops.py` the
comparison and contact scan.  `states-runs-1-2.json` and `states-run-3.json`
keep the states of the earlier runs.  The workflow is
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

Superseded runs 51548720434, 51550133824, and 51550174456 were cancelled.

## Outcome

ee15466cd: 61 commits on treewide/unfold-repeats da3996558, with 10 new
commits, a new message for 23717781d (3d606996d), and four commits of
eee2d24bb dropped (8b77131a0, 76cb3cb5f, 38a6aa3c8, 247f09780).  The pull
request description lists the contacts, the gaps, and the variants behind
each commit.
