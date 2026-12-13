<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: Makefile build of all 2,123 pieces and the Haunt site, sharded over 16 GNU/Linux runners with cached incremental rebuilds

`mutopia/` is a snapshot of the unpushed `build-system` branch of
MutopiaProject/MutopiaProject, based on the `flake-dev-shell` branch of
pull request 1148.  `.github/workflows/mutopia-build-system.yml` runs it
as the branch's `.github/workflows/pages.yml` would, without the
deployment: 16 `ubuntu-latest` jobs run `make pieces SHARD=K/16` in
`nix develop`, each with an `actions/cache` of its stamps and outputs, and
a site job merges them, runs `make site`, writes a report with
`mutopia-report.sh`, and packages `dist/` with
`actions/upload-pages-artifact`.

## Runs

| Run | Change | Outcome |
|---|---|---|
| 49171042744 | First build, cold caches | 16 shards passed in 103 to 388 s of `make` each on 4 CPUs; site job failed on a catalog bug (8 pieces without a composer header) |
| 49173998108 | Catalog and report fixed | Every shard restored its cache and engraved nothing (jobs 29 to 36 s); site job passed in 72 s; `github-pages` artifact 725,822,285 bytes |
| 49174422922 | Old Makefile symlinks removed, real Makefiles hashed | Exactly the 49 pieces with a Makefile rebuilt (20 engraved, 29 failed as before); run 295 s |

## Results

- LilyPond 2.26.0 engraved 1,733 of 2,123 pieces (81%).  2,120 pieces
  declare an older series and were converted with `convert-ly` in a
  scratch copy; 390 failed.
- About 150 of the failures come from three Scheme functions that later
  LilyPond removed and `convert-ly` does not convert:
  `override-auto-beam-setting` (69 pieces), `staff-space` (71), and
  `set-octavation` (10).
- Engraving took 14,197 s summed over the pieces.  The slowest piece,
  MozartWA/KV250/kv250, took 236 s.
- `dist/` is 790.2 MB in 12,664 files: 780.1 MB of piece files (A4 PDFs
  352.2 MB, letter PDFs 352.1 MB, previews 43 MB, sources 17.5 MB, MIDI
  15.1 MB) and 10.1 MB of site, of which Pagefind is 2.1 MB.  No
  PostScript is published.
- Scaled to every piece engraving, `dist/` would be about 970 MB, close to
  the 1 GB limit of a GitHub Pages site.
- Haunt 0.3.0 and Pagefind 1.6.0 build the site of 1,733 pieces in about
  4 s.
- Messages "Fontconfig error: No writable cache directories" appear in 11
  logs of pieces that engraved; they come from parallel LilyPond runs
  creating the font cache and are harmless.

The `evidence` artifact of each run holds `report.md`, the catalog, the
metadata, and the LilyPond log of every piece.
