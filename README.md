<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: review of treewide/pitch (MutopiaProject#1185) at 2b98cb87e with the tooling of #1176 at e76437c93, with a collision scan of every PDF

Review of <https://github.com/MutopiaProject/MutopiaProject/pull/1185>
at 2b98cb87e (55 commits on 37e804ce2), engraved with LilyPond 2.26.0
and the tooling of
<https://github.com/MutopiaProject/MutopiaProject/pull/1176> at its head
e76437c93, compared with run 50594933420 of
`mutopia/2026-12-20-fix-1185e`, which engraved the same tree with the
tooling at 3b264e4d0.  All jobs run on `ubuntu-latest`.

## Files

- `mutopia-review-1185f/ftp.diff`: the tree of 2b98cb87e under ftp/,
  applied to the tree of e76437c93
  (`git diff e76437c93 $(git merge-tree --write-tree e76437c93 2b98cb87e) -- ftp`),
  byte for byte the `ftp.diff` of `mutopia/2026-12-20-fix-1185e`.
- `mutopia-review-1185f/k581-variants.py`: k581-bare, without the
  extra-offset helpers and overrides that k581 keeps, and k581-nodir,
  without its direction commands.
- `mutopia-review-1185f/scan.py`: `collide.py` on a range of pages, with
  the source lines of the point-and-click links that meet each contact.
- `mutopia-review-1185f/gaps.py`: pages compressed below 5 staff spaces
  between staves.
- `mutopia-review-1185f/events.ly`: the event dump of the earlier
  sessions, with articulations and trill spans.

## Runs
