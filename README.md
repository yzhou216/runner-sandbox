<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: collection pages with their descriptions and files, from the collection-info branch

The workflow `mutopia-collection-info.yml` checks out the `collection-info`
branch of yzhou216/MutopiaProject at defabc547, stacked on
`contributing`, which shows `collections/KEY/collection-info.dat` on the
page of each collection and publishes the files that it links to, with
the PDFs that `make books` engraves from the LilyPond files under
`collections/`.

The site job builds one piece of each collection (`PIECES_UNDER`), the
three books, and the site, under `/` and `/MutopiaProject/`.  It then
builds the whole archive from `mutopia-collection-info/catalog.json`, the
catalog of an earlier full build, with the descriptions added as
`site/catalog.jq` adds them, again under both paths.
`mutopia-collection-info/check-collections.py` checks that each page of a
collection with a description shows it as elements, followed by the
heading Pieces, that pages of other collections show neither, and that
every link and image on a collection page that stays on the site leads to
a file in the build.  A last step checks with `make --question` that the
site and the catalog are built again when a file under `collections/` is
changed, added, or removed, and that a book is engraved again when its
source changes.  The flake job runs `nix flake check`.

## Runners

`ubuntu-latest` for both jobs.

## Outcome

Run 49248315110 succeeded:

- The three books engraved: `boekje.ly` (A4 and letter, 7 pages),
  `sor_op2.ly` (converted from 2.6.3, 6 and 7 pages), and
  `hymnproject.ly` (one PDF on 11x17 paper, 16 pages).
- All 22 collection pages of the whole archive, and the 9 of the small
  build, pass the checks under `/` and `/MutopiaProject/`.  haystrq has a
  description but no page, since none of its pieces engrave
  (HaydnFJ/O76/op76-n1 fails, and op76-n2 to op76-n6 hold only a
  symbolic link to its -lys directory, which the build does not follow).
- make rebuilt the site after a description or `notes-1.png` was touched,
  rebuilt the catalog after a description was removed, and engraved only
  `sor_op2.ly` again after it was touched.
- `nix flake check` passed, with the books engraved in the website check.
