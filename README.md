<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Mutopia Project: website preview of MutopiaProject#1227 (La Espero, two editions) at d0e212c16, built on master's shards and served through a Cloudflare quick tunnel

Run 51196030684 of
[mutopia-la-espero-preview.yml](.github/workflows/mutopia-la-espero-preview.yml)
served the whole Mutopia Project website with both editions of La Espero
from an `ubuntu-latest` runner at
<https://tenant-arabic-push-contests.trycloudflare.com/piece/MenudeMenilF/la-espero/>
and
<https://tenant-arabic-push-contests.trycloudflare.com/piece/MenudeMenilF/la-espero-song/>
from 23:20 UTC on 2026-12-22 for 120 minutes.

The pull request adds `catalog/composers.scm` entry `MenudeMenilF` and the
pieces `ftp/MenudeMenilF/la-espero` (piano solo) and
`ftp/MenudeMenilF/la-espero-song` (voice and piano) to master e47a25fe0.
The job checks out the pull request at d0e212c16, downloads the 16
`shard-*` artifacts of run 51040308238 of MutopiaProject/MutopiaProject,
the Pages run of e47a25fe0, and runs `make unpack`, so `make site`
engraved only the two new pieces.  The quick tunnel starts before the
build, so the site is built with `SITE_URL` set to the tunnel's address
and `SITE_PATH=/`.

## Results

- From the start of the job to the preview: under 1 minute.  `make
  summary` reports 2 pieces engraved and 0 failed.
- `make PIECES_UNDER=ftp/MenudeMenilF check-pieces check-glyphs
  check-composers check-typesetters check-instruments check-styles`
  passed, and the LilyPond logs of both pieces are empty.
- Through the tunnel, `/`, `/composer/`, `/latest/`, both piece pages, both
  A4 PDFs (as `application/pdf`), and both MIDI files (as `audio/mid`)
  returned 200.
- The artifact `la-espero` holds `ftp/` and `piece/` of both pieces from
  the built site, and `preview-url` the addresses and the logs.

## Checks through the tunnel

The checks ask Cloudflare's resolver directly, since the runner's
resolver may cache a lookup made before the tunnel's host name existed.
Two runs failed in those checks after the site was built:

- Run 51192329005: a lookup failed with "Could not resolve host" right
  after one had succeeded.  The checks now retry with `--retry 10
  --retry-all-errors`.
- Run 51195124333: `/` and `/composer/` answered, then every connection
  failed "after 0 ms", which fits an address from an AAAA record on a
  runner without IPv6.  The checks now pass `--ipv4`.

## Earlier run

Run 50973391799 served the piano edition alone, at 6b017fdf9 on master
773735808, from 04:37 to about 06:37 UTC on 2026-12-22.
