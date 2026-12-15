<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: full build with every open fix branch merged into collection-pages, 2,127 of 2,128 pieces engrave with LilyPond 2.26.0

## Tree

[mutopia-merge.sh](mutopia-merge.sh) builds the tree in each job from
<https://github.com/MutopiaProject/MutopiaProject>, with every commit
pinned, and fails unless the result has tree
`ae97e4744028970064eb37c6a61c49db77f4560e`, which `git merge-tree` gave for
the same merges before the push.

Base: `collection-pages` at `844f1415de0def6a73b5c3ebef94dfb843ca5a76`, the
top of the stack #1174, #1172, #1176.

Merged with `git merge --no-edit`, in this order:

| Branch | Pull request | Head |
|---|---|---|
| `treewide/hymn-layout-spacing` | #1177 | `f2ae7a8edf9f71f38c2eaae1bd8748ada3849d73` |
| `treewide/unfold-repeats` | #1178 | `b6aac8e64580c103ad264b611483ccaf8bbc6467` |
| `treewide/other-2` | #1180 | `19f1c9955420a37f23bef6d944dbec3c6ed3cf1b` |
| `treewide/syntax` | #1181 | `cea390b27854715291fb7baa642b9dc6627ac8c3` |
| `treewide/other-1` | #1182 | `b0d8d7ae0556ee6991157132db4660d4df78466d` |
| `treewide/entries` | #1183 | `0e40837db65783daa5fa6659522b26948551b1bb` |
| `treewide/pitch` | #1185 | `2f23f60f643e7e1c62fd4eaea6c1b72873de7dfc` |
| `treewide/convert-ly-gaps` | #1186 | `c1293b0b52d27541faaad27cb90d9078afdfda3c` |
| `treewide/sceaux-2.26` | #1188 | `012f45701395221c78032b2a8d6dbbba19ee372e` |
| `treewide/guile` | #1189 | `e5707c059887cd79f65027ddcf533a3f299fc2d2` |
| `treewide/auto-beam` | #1190 | `c19dd23ea251489069d381638cf350942c488080` |
| `LullyJB/sceaux-2.26` | #1191 | `81c30818e1a427af7d8a4fc2e155d7dba1f889e1` |

Picked with `git cherry-pick` from `piece-tools` (#1149, head
`7fdf94ac2c8dbc262c8bbd9879a18efa6acb4ee6`), the 8 piece commits:

- `097342c8cd3342d65b7af21d0661b02b95deb951` RachmaninoffS/O23/rach-prelude23-02
- `944a0d93fc1617cba9b54d2dc58ea73b66a19be0` RachmaninoffS/O23/rach-prelude23-03
- `bae728d90b5fb275aaf43f2a80ed76b2eb214c58` DebussyC/L117/L117-prel-4
- `63531082fca27bd25ddbd7f978c5b578093042b1` JoplinS/sugar-cane
- `b7af1a45af3887f51b24fc732278948595fbbf86` MehulEN/Symphonie-1
- `0864254783f2cc26291cf8546ebb4c100487da5d` BuxtehudeD/Wv4/BuxWV4_AllesWasIhrTut
- `7edfb433e3104e1792e3e0f95cc661d2b9924823` BachJS/BWV582/Passacaglia
- `7fdf94ac2c8dbc262c8bbd9879a18efa6acb4ee6` HandelGF/HWV17/giulio-cesare

Left out: `ea39de73826a3ca1283776ba40858b56a62d0052` (`flake: add piece
command to engrave and upgrade pieces`), the first commit of `piece-tools`.
Merging `piece-tools` into the tree above conflicts in `.gitignore`,
`README.rst` (deleted by the stack, extended by the commit), and
`flake/lilypond.nix`, all from that commit.  None of the three files takes
part in the build.

## Workflows

Both run on `ubuntu-latest`, and each runs only when its own file changes.

- [mutopia-combined-build.yml](.github/workflows/mutopia-combined-build.yml)
  runs the steps of the `pages.yml` of `collection-pages`: 16 shard jobs with
  `make prune` and `make pack` with `SHARD=K/16`, then a site job with
  `make unpack`, `make site`, `make summary`, and `make --keep-going check`,
  all in `nix develop`, and `actions/upload-pages-artifact` of `dist/`.  It
  has no cache and no deployment, and `make site` keeps the default
  `SITE_URL` and `SITE_PATH=/`, since the sandbox has no Pages.
- [mutopia-combined-preview.yml](.github/workflows/mutopia-combined-preview.yml),
  from `templates/web-preview.yml` of `runner-sandbox/2026-12-14-web-preview`,
  serves the `github-pages` artifact of the build run with static-web-server
  through a Cloudflare quick tunnel for 120 minutes.
  [scripts/preview-url.sh](scripts/preview-url.sh) comes from the same
  branch.

## Outcome

Run 49544024423 succeeded in 15 minutes, from 12:50 to 13:05 UTC on
2026-12-15, from a cold start; the slowest shard took 13 minutes.  The
`evidence` artifact holds `summary.md`, `check.log`, `site.log`, the
catalog, and the metadata and log of every piece.

- `make summary`: 2,127 engraved, 1 failed, of 2,128 pieces.
- `make --keep-going check`: `check-pieces` failed on that one piece.
  `check-glyphs` passed: no piece lacks characters, against 9 in
  `mutopia/2026-12-14-failure-triage`.  `check-composers` passed: all 323
  composer directories have an entry in `datafiles/composers.toml`.
- Of the 390 pieces that failed in run 49224096389 of
  `mutopia/2026-12-14-repo-cleanup` (1,733 of 2,123 engraved), 389 now
  engrave.  No other piece fails.
- VivaldiA/O8/winter still fails, with the same error as in the triage.
  Its fix is #1085, which is not among the merged branches:

  ```text
  winter-lys/winter3.ly:172:6: error: Guile signaled an error for the expression beginning here
  Unbound variable: override-auto-beam-setting
  fatal error: failed files: "winter-cello.ly"
  ```

- The 5 pieces beyond the 2,123 of the baseline are HaydnFJ/O76/op76-n2 to
  op76-n6, which the build finds through the scores list of
  `treewide/entries` (b376e1687).  All 5 engrave.

## Preview

Run 49547059380 serves the 1,172 MiB `github-pages` artifact at
<https://emphasis-mai-sail-sunday.trycloudflare.com/> from 13:08 UTC until
about 15:08 UTC on 2026-12-15.  Cloudflare refused the first three tunnels
with 429 "Tunnelstore request failed", and the fourth attempt got one.
Through the URL, the home page, `piece/HandelGF/HWV17/giulio-cesare/`, and
`piece/AbtF/Vocalise1/` returned 200, and
`ftp/HandelGF/HWV17/giulio-cesare/giulio-cesare-a4.pdf` returned 200 as
`application/pdf`.  To stop it sooner:

```sh
gh run cancel 49547059380 --repo yzhou216/runner-sandbox
```
