<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: website preview of MutopiaProject#1227 (La Espero) at 6b017fdf9, built on master's shards and served through a Cloudflare quick tunnel

Run 50973391799 of
[mutopia-la-espero-preview.yml](.github/workflows/mutopia-la-espero-preview.yml)
served the whole Mutopia Project website with La Espero from an
`ubuntu-latest` runner at
<https://oregon-preview-bond-shepherd.trycloudflare.com/piece/MenudeMenilF/la-espero/>
from 04:37 to about 06:37 UTC on 2026-12-22.

The pull request adds `catalog/composers.scm` entry `MenudeMenilF` and the
piece `ftp/MenudeMenilF/la-espero` to master 773735808.  The job checks out
the pull request at 6b017fdf9, downloads the 16 `shard-*` artifacts of run
50947035644 of MutopiaProject/MutopiaProject, the Pages run of 773735808,
and runs `make unpack`.  The stamps of every other piece match, so
`make site` engraved only La Espero.  The quick tunnel starts before the
build, so the site is built with `SITE_URL` set to the tunnel's address and
`SITE_PATH=/`.

## Results

- From the start of the job to the preview: 1 minute 34 seconds.  The
  shards downloaded in 5 seconds, `make unpack` took 24 seconds, and
  `make site` 44 seconds.  The first tunnel attempt succeeded.
- `make PIECES_UNDER=ftp/MenudeMenilF/la-espero check-pieces check-glyphs
  check-composers check-typesetters check-instruments check-styles` passed,
  and the LilyPond log of the piece is empty.
- `make --keep-going check` failed as it does in run 50947035644: 313 of
  2131 pieces failed (313 of 2130 there), 3 lack characters, 2 name a
  typesetter with no entry, and the book `sorop2` failed.  The piece adds
  no failure.
- Through the tunnel, `/`, `/piece/MenudeMenilF/la-espero/`, `/composer/`,
  `/latest/`, `la-espero-a4.pdf` (as `application/pdf`), and
  `la-espero.mid` (as `audio/mid`) returned 200.
- The artifact `la-espero` holds `ftp/MenudeMenilF/la-espero/` and
  `piece/MenudeMenilF/la-espero/` of the built site, and `preview-url` the
  address and the logs.
