<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# geoai's object storage before its pull request, on four platforms and in NixOS virtual machines

`geoai/` is a snapshot of the working tree of
[yiyu/geoai](https://codeberg.org/yiyu/geoai): master at 844a6a2 plus the
uncommitted object storage changes of branch `t3/object-storage-tiff-files`.
Those let geoai read and write rasters named by URLs, such as
`s3://bucket/flood.tif`, from the command line and from Python, and read each
input of `geoai run` once.  `.gitattributes` is left out, so that the test
data is stored as plain files rather than through Git LFS.  geoai ignores its
`flake.lock`, so the runs resolved nixpkgs-unstable 478c831 (2026-12-01).

The workflow has four jobs:

- `vm`: `storage.nix`, two NixOS virtual machines under KVM.  `storage` runs
  Garage behind nginx with TLS from a test CA; `client` trusts the CA through
  `security.pki` and runs geoai, its Python package, s5cmd, and GDAL.  It
  extends the test of branch `geoai/2026-11-26-object-storage-vm`.
- `flake-check`: `nix flake check` on the snapshot, Python tests included.
- `native`, on ubuntu-latest, ubuntu-24.04-arm, macos-latest, and
  windows-latest: `cargo test`, `geoai info` on GDAL's `byte.tif` over HTTPS
  and on a tile of AWS's public `elevation-tiles-prod` bucket without
  credentials, then the Python package installed with pip, its pytest
  suite, and `geoai.read_grid` on the HTTPS file.
- `windows-master`: the catalog tests of master at 844a6a2 on Windows, to
  tell failures of master from those of the change.

## Result

Run 47091095476 (commit b496f74):

| Job | Outcome |
| --- | --- |
| `vm` | passed, test script 77 seconds |
| `flake-check` | passed |
| `native (ubuntu-latest)` | passed |
| `native (ubuntu-24.04-arm)` | passed |
| `native (macos-latest)` | passed |
| `native (windows-latest)` | storage, HTTPS, S3, and Python all passed; 2 tests of master failed, below |
| `windows-master` | failed: master fails the same catalog test |

The `vm` subtests:

- Earthquake outputs written to S3 equal those written to disk (`cmp`), with
  inputs from local disk, S3, and an HTTPS server, and with `--like` an S3
  object.
- `geoai run` read `PGA_250y.tif` from S3 once and from the HTTPS server once.
- A Python script read the grid of an S3 object, evaluated the earthquake
  hazard on an S3 input, and wrote an S3 output equal to the CLI's.
- A 55 MB output went up in several parts, each and the completion 200.
- `geoai info` gave the same text for an object as for its local copy, and
  `gdalinfo /vsis3/` read it with range requests (206).
- A missing object, a wrong secret key, and a bundle without the test CA in
  `SSL_CERT_FILE` failed with `not found`, `403 Forbidden`, and
  `invalid peer certificate: UnknownIssuer`.

## Windows failures of master

Both fail on Windows whatever the change, and neither touches storage:

- `tests/catalog.rs` `files_may_require_the_same_library` asserts that an
  error names `library/common.scm`, which Windows prints as
  `library\common.scm`.  `windows-master` fails it the same way at 844a6a2.
- `tests/cli.rs` `later_hazards_replace_earlier_ones` points
  `XDG_CONFIG_HOME` at its user directory, which geoai follows only on POSIX
  systems; Windows uses `%APPDATA%`.  The test and the catalog code are the
  same as on master.

## Earlier run

Run 47087320964 (commit 14e4a31) passed `vm` and `flake-check`.  Its `native`
jobs ran pytest in `geoai/python` after a plain `pip install`, so Python
imported the sources there, which lack the built module.  The second commit
installs the package editable, as `maturin develop` does, and runs every
test with `--no-fail-fast`.
